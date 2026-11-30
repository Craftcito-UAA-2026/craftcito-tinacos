"""Craftcito API MVP: una API, tres fragmentos físicos, eventos para analítica."""
import os
import uuid
from decimal import Decimal
from pathlib import Path

import psycopg
from fastapi import Depends, FastAPI, File, HTTPException, Query, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from psycopg.types.json import Jsonb

from app.auth import (
    current_user, hash_password, issue_token, require_staff, verify_password,
)
from app.bitacora import registrar, seudonimo_correo
from app.cifrado import CifradoError, cifrar
from app.config import ZONES
from app.db import connect
from app.domain import PedidoInvalidoError, calcular_total
from app.schemas import LoginInput, OrderInput, RegisterInput, StockAdjustment, Zone
from app.tracking import PATH, tracking_since
from app.roles import router as roles_router

app = FastAPI(
    title="Craftcito — tienda de materiales hidráulicos",
    description="MVP académico con inventario transaccional y entregas SIMULADAS.",
    version="0.1.0",
)
origins = [x.strip() for x in os.environ.get("CORS_ORIGINS", "http://localhost:8085").split(",") if x.strip()]
app.add_middleware(CORSMiddleware, allow_origins=origins, allow_credentials=False,
                   allow_methods=["GET", "POST"], allow_headers=["Authorization", "Content-Type"])
app.include_router(roles_router)

@app.get("/health")
def health():
    result = {}
    for zone in ZONES:
        try:
            with connect(zone) as conn, conn.cursor() as cur:
                cur.execute("SELECT 1 AS ok")
                result[zone] = cur.fetchone()["ok"] == 1
        except psycopg.Error:
            result[zone] = False
    return {"service": "craftcito-api", "postgres": result, "ready": all(result.values())}

@app.post("/v1/auth/register", status_code=201)
def register(body: RegisterInput):
    try:
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute(
                "INSERT INTO usuarios(nombre,email,password_hash,rol) VALUES (%s,%s,%s,'cliente') RETURNING id,rol",
                (body.nombre.strip(), str(body.email).lower(), hash_password(body.password)),
            )
            user = cur.fetchone()
    except psycopg.errors.UniqueViolation:
        raise HTTPException(409, "El correo ya está registrado") from None
    registrar("registro", usuario_id=user["id"], rol="cliente")
    return {"token": issue_token(user["id"], user["rol"]), "role": "cliente"}

@app.post("/v1/auth/login")
def login(body: LoginInput):
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT id,password_hash,rol FROM usuarios WHERE email=%s", (str(body.email).lower(),))
        user = cur.fetchone()
    if not user or not verify_password(body.password, user["password_hash"]):
        registrar("login_fallido", correo=seudonimo_correo(str(body.email)))
        raise HTTPException(401, "Credenciales inválidas")
    registrar("login_exitoso", usuario_id=user["id"], rol=user["rol"])
    return {"token": issue_token(user["id"], user["rol"]), "role": user["rol"]}

@app.get("/v1/products")
def products(
    zona: Zone = "centro",
    q: str | None = Query(default=None, max_length=100),
    categoria: str | None = Query(default=None, max_length=100),
    page: int | None = Query(default=None, ge=1),
    page_size: int = Query(default=24, ge=1, le=100),
):
    """Busca y pagina productos. Sin parámetros nuevos conserva el contrato anterior."""
    termino = q.strip() if q else ""
    categoria = categoria.strip() if categoria else ""
    filtrado = bool(termino or categoria)
    paginar = page is not None or filtrado
    pagina = page or 1

    condiciones = ["p.activo", "s.zona=%s"]
    parametros: list[str] = [zona]
    if termino:
        condiciones.append("(p.nombre ILIKE %s OR p.sku ILIKE %s)")
        parametros.extend([f"%{termino}%", f"%{termino}%"])
    if categoria:
        condiciones.append("c.nombre=%s")
        parametros.append(categoria)
    origen = """FROM productos p JOIN categorias c ON c.id=p.categoria_id
                JOIN inventario_sucursal i ON p.id=i.producto_id
                JOIN sucursales s ON s.id=i.sucursal_id
                WHERE """ + " AND ".join(condiciones)

    with connect(zona) as conn, conn.cursor() as cur:
        if paginar:
            cur.execute("SELECT COUNT(*) AS total " + origen, parametros)
            total = cur.fetchone()["total"]
        consulta = ("""SELECT p.id,p.sku,p.nombre,p.precio, i.existencias,
                              s.id AS sucursal_id, c.nombre AS categoria """
                    + origen + " ORDER BY p.id")
        if paginar:
            consulta += " LIMIT %s OFFSET %s"
            cur.execute(consulta, [*parametros, page_size, (pagina - 1) * page_size])
        else:
            cur.execute(consulta, parametros)
        data = cur.fetchall()

    respuesta = {"zona": zona,
                 "products": [dict(x, precio=float(x["precio"])) for x in data]}
    if paginar:
        respuesta["pagination"] = {
            "page": pagina,
            "page_size": page_size,
            "total": total,
            "total_pages": (total + page_size - 1) // page_size,
            "has_next": pagina * page_size < total,
        }
    return respuesta


@app.get("/v1/categories")
def categories(zona: Zone = "centro"):
    """Categorías disponibles en la zona, con número de referencias activas."""
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT c.nombre, COUNT(DISTINCT p.id) AS productos
                       FROM categorias c
                       JOIN productos p ON p.categoria_id=c.id
                       JOIN inventario_sucursal i ON i.producto_id=p.id
                       JOIN sucursales s ON s.id=i.sucursal_id
                       WHERE p.activo AND s.zona=%s
                       GROUP BY c.id,c.nombre ORDER BY c.nombre""", (zona,))
        data = cur.fetchall()
    return {"zona": zona, "categories": data}

@app.post("/v1/orders", status_code=201)
def create_order(body: OrderInput, user: dict = Depends(current_user)):
    if user["rol"] != "cliente":
        raise HTTPException(403, "Solo las cuentas cliente pueden comprar")
    # Zona y sucursal se validan en la BD: los datos enviados por el cliente no son autoridad.
    unique_ids = [x.producto_id for x in body.items]
    if len(unique_ids) != len(set(unique_ids)):
        raise HTTPException(422, "No repitas productos; agrupa cantidades")
    try:
        with connect(body.zona) as conn, conn.cursor() as cur:
            cur.execute("SELECT id FROM sucursales WHERE id=%s AND zona=%s", (body.sucursal_id, body.zona))
            if not cur.fetchone():
                raise HTTPException(404, "Sucursal inexistente para la zona")
            lineas = []
            for item in body.items:
                cur.execute("SELECT precio FROM productos WHERE id=%s AND activo=TRUE", (item.producto_id,))
                p = cur.fetchone()
                if not p:
                    raise HTTPException(404, f"Producto {item.producto_id} inexistente")
                lineas.append((Decimal(p["precio"]), item.cantidad))
            total = calcular_total(lineas)
            cur.execute("""INSERT INTO pedidos(cliente_usuario_id,sucursal_id,zona,total)
                           VALUES (%s,%s,%s,%s) RETURNING id,creado_en""",
                        (user["id"], body.sucursal_id, body.zona, total))
            pedido = cur.fetchone()
            for item, (precio, _) in zip(body.items, lineas, strict=True):
                # TRIGGER controla concurrencia y descuento. Si falla, se revierte TODO.
                cur.execute("""INSERT INTO detalle_pedido(pedido_id,producto_id,cantidad,precio_unitario)
                               VALUES (%s,%s,%s,%s)""",
                            (pedido["id"], item.producto_id, item.cantidad, precio))
            cur.execute("INSERT INTO entregas(pedido_id) VALUES (%s)", (pedido["id"],))
            cur.execute("INSERT INTO pagos_simulados(pedido_id) VALUES (%s)", (pedido["id"],))
            event = {"event_id": str(uuid.uuid4()), "order_id": pedido["id"],
                     "zone": body.zona, "total": float(total), "simulated": True,
                     "created_at": pedido["creado_en"].isoformat()}
            cur.execute("INSERT INTO eventos_outbox(tipo,payload) VALUES (%s,%s)",
                        ("pedido_confirmado", Jsonb(event)))
    except psycopg.Error as exc:
        if exc.sqlstate in ("P0001", "23514"):
            raise HTTPException(409, "Stock insuficiente; no se registró ningún pedido") from None
        raise
    except PedidoInvalidoError as exc:
        raise HTTPException(422, str(exc)) from None
    return {"id": pedido["id"], "zona": body.zona, "total": float(total),
            "estado": "confirmado", "pagado": "simulado", "simulation": True}

@app.get("/v1/orders/me")
def my_orders(user: dict = Depends(current_user)):
    result = []
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("""SELECT id,zona,estado,total,creado_en FROM pedidos
                           WHERE cliente_usuario_id=%s ORDER BY creado_en DESC LIMIT 50""", (user["id"],))
            result.extend({**row,"total":float(row["total"])} for row in cur.fetchall())
    return sorted(result, key=lambda r: r["creado_en"], reverse=True)

def owned_order(zone: str, order_id: int, user: dict) -> dict:
    with connect(zone) as conn, conn.cursor() as cur:
        cur.execute("SELECT id,cliente_usuario_id,total,creado_en,estado FROM pedidos WHERE id=%s", (order_id,))
        order = cur.fetchone()
    if order is None:
        raise HTTPException(404, "Pedido no encontrado")
    is_owner = order["cliente_usuario_id"] == user["id"]
    is_staff = user["rol"] in ("admin", "operador")
    is_assigned_driver = False
    if user["rol"] == "repartidor":
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute(
                """SELECT 1 FROM entregas WHERE pedido_id=%s
                   AND repartidor_usuario_id=%s""",
                (order_id, user["id"]),
            )
            is_assigned_driver = cur.fetchone() is not None
    if not (is_owner or is_staff or is_assigned_driver):
        raise HTTPException(404, "Pedido no encontrado")
    return order

@app.get("/v1/orders/{zona}/{order_id}/tracking")
def tracking(zona: Zone, order_id: int, user: dict = Depends(current_user)):
    order = owned_order(zona, order_id, user)
    state = tracking_since(order["creado_en"])
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute(
            """SELECT estado,repartidor_usuario_id FROM entregas
               WHERE pedido_id=%s""", (order_id,),
        )
        delivery = cur.fetchone()
    if delivery and delivery["repartidor_usuario_id"] is not None:
        stages = {
            "asignado": ("Repartidor asignado; esperando aceptación", 0.08),
            "aceptado": ("El repartidor aceptó el pedido", 0.20),
            "recogido": ("Material recogido en sucursal", 0.45),
            "en_ruta": ("Pedido en ruta (posición simulada)", 0.70),
            "entregado": ("Entrega registrada por el repartidor", 1.0),
        }
        message, progress = stages.get(
            delivery["estado"], ("Estado pendiente", 0.0)
        )
        # El icono del mapa usa puntos ficticios asociados a cada etapa.
        # Nunca representa la posición GPS real del repartidor.
        position = {
            "asignado": PATH[0], "aceptado": PATH[0],
            "recogido": PATH[3], "en_ruta": PATH[5],
            "entregado": PATH[-1],
        }.get(delivery["estado"], PATH[0])
        state.update(stage=delivery["estado"], message=message,
                     progress=progress, driver_assigned=True,
                     latitude=position[0], longitude=position[1],
                     real_gps=False, simulation=True)
    else:
        # Sin asignación, la tienda espera al repartidor. La ruta dibujada
        # sigue siendo ficticia; no se inventa una aceptación de entrega.
        state.update(
            stage="sin_asignar",
            message="Pedido confirmado. Esperando asignación de repartidor.",
            progress=0.0,
            latitude=PATH[0][0], longitude=PATH[0][1],
            driver_assigned=False, real_gps=False, simulation=True,
        )
    return {"order_id": order_id, "zona": zona, **state}

@app.post("/v1/orders/{zona}/{order_id}/evidence")
async def evidence(zona: Zone, order_id: int, file: UploadFile = File(...),
                   user: dict = Depends(current_user)):
    # Cámara / galería: muestra de integración; sin exposición pública del archivo.
    owned_order(zona, order_id, user)
    if user["rol"] not in ("repartidor", "admin"):
        raise HTTPException(403, "Solo repartidor asignado o admin puede adjuntar evidencia")
    if file.content_type not in ("image/jpeg", "image/png"):
        raise HTTPException(415, "Solo JPEG y PNG")
    data = await file.read(2_000_001)
    if len(data) > 2_000_000:
        raise HTTPException(413, "Máximo 2 MB")
    valid = (data.startswith(b"\xff\xd8\xff") or data.startswith(b"\x89PNG\r\n\x1a\n"))
    if not valid:
        raise HTTPException(415, "El contenido no es una imagen válida")
    suffix = ".png" if data.startswith(b"\x89PNG") else ".jpg"
    storage = Path("runtime/evidence")
    storage.mkdir(parents=True, exist_ok=True)
    filename = f"{uuid.uuid4().hex}{suffix}.enc"
    # Cifrado en reposo (AES-256-GCM); el pedido se usa como dato asociado.
    try:
        blob = cifrar(data, f"{zona}:{order_id}".encode())
    except CifradoError:
        raise HTTPException(503, "Almacenamiento cifrado no configurado") from None
    (storage / filename).write_bytes(blob)
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("UPDATE entregas SET evidencia_archivo=%s,actualizado_en=now() WHERE pedido_id=%s",
                    (filename,order_id))
    return {"saved": True, "file_id": filename, "public": False}

@app.post("/v1/inventory/adjust")
def adjust_stock(body: StockAdjustment, user: dict = Depends(require_staff)):
    try:
        with connect(body.zona) as conn, conn.cursor() as cur:
            cur.execute("CALL sp_ajustar_inventario(%s,%s,%s)",
                        (body.sucursal_id, body.producto_id, body.delta))
            cur.execute("SELECT fn_stock_disponible(%s,%s) AS stock",
                        (body.sucursal_id,body.producto_id))
            count = cur.fetchone()["stock"]
    except psycopg.Error as exc:
        if exc.sqlstate in ("P0001", "23514"):
            raise HTTPException(409, "Ajuste no autorizado por stock") from None
        raise
    return {"zona": body.zona, "existencias": count}

@app.get("/v1/admin/metrics")
def metrics(user: dict = Depends(require_staff)):
    result = {}
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("""SELECT COUNT(*) AS pedidos,
                           COALESCE(SUM(total),0) AS ventas FROM pedidos""")
            row = cur.fetchone()
            cur.execute("SELECT COUNT(*) AS conexiones FROM pg_stat_activity WHERE datname=current_database()")
            row2 = cur.fetchone()
            cur.execute("SELECT pg_database_size(current_database()) AS bytes")
            row3 = cur.fetchone()
            result[zone] = {"pedidos": row["pedidos"],"ventas_simuladas":float(row["ventas"]),
                            "conexiones":row2["conexiones"],"almacenamiento_bytes":row3["bytes"]}
    return result

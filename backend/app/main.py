"""Craftcito API MVP: una API, tres fragmentos físicos, eventos para analítica."""
import uuid
from typing import Literal
from contextlib import asynccontextmanager
from pathlib import Path

import psycopg
from fastapi import Depends, FastAPI, File, HTTPException, Query, Request, UploadFile
from fastapi.exception_handlers import request_validation_exception_handler
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.auth import (
    current_user, hash_password, issue_token, require_admin, require_staff, verify_password,
)
from app.bitacora import registrar, seudonimo_correo
from app.cifrado import CifradoError, cifrar
from app.config import ZONES, cors_origins, en_produccion
from app.db import connect
from app.domain import PedidoInvalidoError
from app.limite import cuenta_bloqueada, fallos_por_cuenta, proteger_autenticacion
from app import alineacion_promociones as alineacion
from app import promociones as promos
from app.pedidos import PedidoError, cancelar_pedido, cotizar_pedido, registrar_pedido
from app.precios import PrecioInvalidoError, dinero
from app.schemas import (
    LoginInput, OrderInput, PromotionInput, PromotionStateInput, QuoteInput, RegisterInput,
    StockAdjustment, Zone,
)
from app.tracking import PATH, tracking_since
from app.roles import router as roles_router
from app.simulacion import rutas as simulador


@asynccontextmanager
async def ciclo_de_vida(_app):
    simulador.iniciar()   # solo si SIM_ACTIVO=1
    vigilante = alineacion.vigilante_del_entorno()   # solo si PROMOCIONES_REVISION_SEG > 0
    if vigilante:
        vigilante.iniciar()
    yield
    if vigilante:
        vigilante.detener()
    simulador.detener()


# En producción no se publica la documentación interactiva (/docs, /openapi.json).
_docs = {} if not en_produccion() else {"docs_url": None, "redoc_url": None, "openapi_url": None}
app = FastAPI(
    title="Craftcito — tienda de materiales hidráulicos",
    description="MVP académico con inventario transaccional y entregas SIMULADAS.",
    version="0.2.0",
    lifespan=ciclo_de_vida,
    **_docs,
)
app.add_middleware(CORSMiddleware, allow_origins=cors_origins(), allow_credentials=False,
                   # PUT y PATCH: edición y activación de promociones desde la web de administración.
                   allow_methods=["GET", "POST", "PUT", "PATCH"], allow_headers=["Authorization", "Content-Type"])


@app.middleware("http")
async def cabeceras_seguridad(request: Request, call_next):
    """Cabeceras defensivas también cuando la API se expone sin el gateway nginx."""
    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "DENY")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    response.headers.setdefault("Cross-Origin-Resource-Policy", "same-site")
    response.headers.setdefault("Cache-Control", "no-store")
    if request.url.scheme == "https" or request.headers.get("x-forwarded-proto") == "https":
        response.headers.setdefault("Strict-Transport-Security", "max-age=31536000; includeSubDomains")
    return response
app.include_router(roles_router)
app.include_router(simulador.router)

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

@app.post("/v1/auth/register", status_code=201, dependencies=[Depends(proteger_autenticacion)])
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

@app.post("/v1/auth/login", dependencies=[Depends(proteger_autenticacion)])
def login(body: LoginInput):
    correo = str(body.email).lower()
    cuenta_bloqueada(correo)
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT id,password_hash,rol FROM usuarios WHERE email=%s", (correo,))
        user = cur.fetchone()
    if not user or not verify_password(body.password, user["password_hash"]):
        fallos_por_cuenta.registrar(correo)
        registrar("login_fallido", correo=seudonimo_correo(correo))
        raise HTTPException(401, "Credenciales inválidas")
    fallos_por_cuenta.limpiar(correo)
    registrar("login_exitoso", usuario_id=user["id"], rol=user["rol"])
    return {"token": issue_token(user["id"], user["rol"]), "role": user["rol"]}

# Mejor promoción vigente por producto (una sola, sin acumular): la de mayor porcentaje.
_PROMO_LATERAL = """LEFT JOIN LATERAL (
        SELECT pr.codigo, pr.nombre, pr.porcentaje FROM promociones pr
        WHERE pr.activa AND pr.inicio <= now() AND now() < pr.fin
          AND (pr.producto_id = p.id OR pr.categoria_id = p.categoria_id)
        ORDER BY pr.porcentaje DESC, pr.codigo LIMIT 1) promo ON TRUE"""
# Mismo redondeo que app/precios.py (ROUND_HALF_UP a centavos; round() de NUMERIC en
# PostgreSQL redondea las mitades alejándose de cero). La API recalcula al cotizar.
_PRECIO_FINAL = "round(p.precio * (100 - COALESCE(promo.porcentaje, 0)) / 100, 2)"
_ORDENES = {
    "relevancia": "(p.imagen IS NULL), p.id",
    "precio_asc": _PRECIO_FINAL + " ASC, p.id",
    "precio_desc": _PRECIO_FINAL + " DESC, p.id",
    "nombre": "p.nombre, p.id",
}


@app.get("/v1/products")
def products(
    zona: Zone = "centro",
    q: str | None = Query(default=None, max_length=100),
    categoria: str | None = Query(default=None, max_length=100),
    promocion: bool = Query(default=False, description="Solo productos con descuento vigente"),
    disponible: bool = Query(default=False, description="Solo con existencias en la zona"),
    orden: Literal["relevancia", "precio_asc", "precio_desc", "nombre"] = "relevancia",
    page: int | None = Query(default=None, ge=1),
    page_size: int = Query(default=24, ge=1, le=100),
):
    """Busca, filtra, ordena y pagina productos. Precio original y final calculados por la API.

    Sin ``page`` ni filtros conserva el contrato anterior (lista completa, sin paginación).
    """
    termino = q.strip() if q else ""
    categoria = categoria.strip() if categoria else ""
    filtrado = bool(termino or categoria or promocion or disponible or orden != "relevancia")
    paginar = page is not None or filtrado
    pagina = page or 1

    condiciones = ["p.activo", "s.zona=%s"]
    parametros: list[str] = [zona]
    if termino:
        # Busca en nombre, SKU, marca y categoría. Los comodines del usuario se
        # escapan para que "%" o "_" se busquen como texto literal.
        patron = "%" + termino.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
        condiciones.append("(p.nombre ILIKE %s OR p.sku ILIKE %s OR p.marca ILIKE %s OR c.nombre ILIKE %s)")
        parametros.extend([patron] * 4)
    if categoria:
        condiciones.append("c.nombre=%s")
        parametros.append(categoria)
    if promocion:
        condiciones.append("promo.codigo IS NOT NULL")
    if disponible:
        condiciones.append("i.existencias > 0")
    origen = ("""FROM productos p JOIN categorias c ON c.id=p.categoria_id
                JOIN inventario_sucursal i ON p.id=i.producto_id
                JOIN sucursales s ON s.id=i.sucursal_id """ + _PROMO_LATERAL
              + " WHERE " + " AND ".join(condiciones))

    with connect(zona) as conn, conn.cursor() as cur:
        if paginar:
            cur.execute("SELECT COUNT(*) AS total " + origen, parametros)
            total = cur.fetchone()["total"]
        consulta = ("""SELECT p.id,p.sku,p.nombre,p.precio, i.existencias,
                              s.id AS sucursal_id, c.nombre AS categoria,
                              p.descripcion, p.marca, p.imagen, p.especificaciones,
                              promo.codigo AS promo_codigo, promo.nombre AS promo_nombre,
                              promo.porcentaje AS promo_porcentaje, """
                    + _PRECIO_FINAL + " AS precio_final "
                    + origen + " ORDER BY " + _ORDENES[orden])
        if paginar:
            consulta += " LIMIT %s OFFSET %s"
            cur.execute(consulta, [*parametros, page_size, (pagina - 1) * page_size])
        else:
            cur.execute(consulta, parametros)
        data = cur.fetchall()

    productos = []
    for x in data:
        fila = {k: v for k, v in x.items() if not k.startswith("promo_")}
        fila["precio"] = float(x["precio"])              # precio original (contrato anterior)
        fila["precio_final"] = float(x["precio_final"])
        fila["descuento_pct"] = float(x["promo_porcentaje"] or 0)
        fila["ahorro"] = float(x["precio"] - x["precio_final"])
        fila["promocion"] = ({"codigo": x["promo_codigo"], "nombre": x["promo_nombre"],
                              "porcentaje": float(x["promo_porcentaje"])} if x["promo_codigo"] else None)
        productos.append(fila)
    respuesta = {"zona": zona, "products": productos}
    if paginar:
        respuesta["pagination"] = {
            "page": pagina,
            "page_size": page_size,
            "total": total,
            "total_pages": (total + page_size - 1) // page_size,
            "has_next": pagina * page_size < total,
        }
    return respuesta


@app.get("/v1/promotions")
def promotions(zona: Zone = "centro"):
    """Promociones vigentes (para el banner de la portada)."""
    with connect(zona) as conn, conn.cursor() as cur:
        vigentes = promos.vigentes(cur)
    return {"zona": zona, "promotions": [promos.serializar(p) for p in vigentes]}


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

def _error_pedido(exc: PedidoError) -> HTTPException:
    if exc.detalle:
        return HTTPException(exc.status, {"mensaje": str(exc), **exc.detalle})
    return HTTPException(exc.status, str(exc))


def solo_cliente(user: dict = Depends(current_user)) -> dict:
    if user["rol"] != "cliente":
        raise HTTPException(403, "Solo las cuentas cliente pueden comprar")
    return user


CAMPOS_CONFIRMACION = {"total_esperado", "clave_idempotencia"}


@app.exception_handler(RequestValidationError)
async def validacion(request: Request, exc: RequestValidationError):
    """Las versiones anteriores de la app confirman sin vista previa. No se les acepta el pedido,
    pero reciben un texto que ya saben mostrar en lugar de la lista de errores de validación."""
    errores = exc.errors()
    if request.scope.get("endpoint") is create_order and all(
            e["type"] == "missing" and e["loc"][-1] in CAMPOS_CONFIRMACION for e in errores):
        return JSONResponse(status_code=426, content={
            "detail": "Actualiza Craftcito para confirmar tu pedido (en la web, recarga la página). "
                      "No se registró nada y tu carrito se conserva."})
    return await request_validation_exception_handler(request, exc)


@app.post("/v1/orders/quote")
def quote_order(body: QuoteInput, user: dict = Depends(solo_cliente)):
    """Vista previa del pedido calculada por la API. No crea pedidos ni toca inventario."""
    try:
        return cotizar_pedido(body.zona, body.sucursal_id,
                              [(x.producto_id, x.cantidad) for x in body.items])
    except PedidoError as exc:
        raise _error_pedido(exc) from None
    except PrecioInvalidoError as exc:
        raise HTTPException(422, str(exc)) from None


@app.post("/v1/orders", status_code=201,
          responses={409: {"description": "Cambió el precio o no hay existencias"},
                     426: {"description": "App anterior sin total_esperado o clave_idempotencia"}})
def create_order(body: OrderInput, user: dict = Depends(solo_cliente)):
    # Zona, sucursal, precios y descuentos se calculan en la BD/API: nada de lo enviado
    # por el cliente es autoridad (solo producto, cantidad y el total que vio, para comparar).
    try:
        pedido = registrar_pedido(body.zona, body.sucursal_id,
                                  [(x.producto_id, x.cantidad) for x in body.items],
                                  user["id"], body.destino_nodo,
                                  total_esperado=body.total_esperado,
                                  clave=body.clave_idempotencia)
    except PedidoError as exc:
        raise _error_pedido(exc) from None
    except (PedidoInvalidoError, PrecioInvalidoError) as exc:
        raise HTTPException(422, str(exc)) from None
    return {"id": pedido["id"], "zona": body.zona, "total": float(pedido["total"]),
            "total_texto": dinero(pedido["total"]), "subtotal": dinero(pedido["subtotal"]),
            "descuento": dinero(pedido["descuento"]), "repetido": pedido["repetido"],
            "estado": "confirmado", "pagado": "simulado", "simulation": True}


@app.post("/v1/orders/{zona}/{order_id}/cancel")
def cancel_order(zona: Zone, order_id: int, user: dict = Depends(current_user)):
    """El cliente cancela mientras ningún repartidor haya aceptado; se reponen existencias."""
    try:
        cancelar_pedido(zona, order_id, user["id"])
    except PedidoError as exc:
        raise HTTPException(exc.status, str(exc)) from None
    motor = simulador.motor_actual()
    if motor:
        motor.cancelar(zona, order_id)
    return {"zona": zona, "pedido_id": order_id, "estado": "cancelado"}

@app.get("/v1/orders/me")
def my_orders(user: dict = Depends(current_user)):
    result = []
    for zone in ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute("""SELECT id,zona,estado,total,COALESCE(subtotal,total) AS subtotal,
                                  descuento_total,creado_en FROM pedidos
                           WHERE cliente_usuario_id=%s ORDER BY creado_en DESC LIMIT 50""", (user["id"],))
            result.extend({**row, "total": float(row["total"]), "subtotal": float(row["subtotal"]),
                           "descuento_total": float(row["descuento_total"])} for row in cur.fetchall())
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

@app.get("/v1/orders/{zona}/{order_id}")
def order_detail(zona: Zone, order_id: int, user: dict = Depends(current_user)):
    """Detalle con los precios HISTÓRICOS de cada línea (no cambian con promociones nuevas)."""
    order = owned_order(zona, order_id, user)
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT p.estado, COALESCE(p.subtotal,p.total) AS subtotal, p.descuento_total,
                              s.nombre AS sucursal
                       FROM pedidos p JOIN sucursales s ON s.id=p.sucursal_id WHERE p.id=%s""",
                    (order_id,))
        cabecera = cur.fetchone()
        cur.execute("""SELECT d.producto_id, pr.sku, pr.nombre, pr.imagen, d.cantidad,
                              COALESCE(d.precio_original, d.precio_unitario) AS precio_original,
                              d.precio_unitario, d.descuento_pct, d.promocion_codigo
                       FROM detalle_pedido d JOIN productos pr ON pr.id=d.producto_id
                       WHERE d.pedido_id=%s ORDER BY d.id""", (order_id,))
        lineas = cur.fetchall()
    return {
        "id": order_id, "zona": zona, "estado": cabecera["estado"], "sucursal": cabecera["sucursal"],
        "creado_en": order["creado_en"].isoformat(),
        "subtotal": dinero(cabecera["subtotal"]), "descuento": dinero(cabecera["descuento_total"]),
        "total": dinero(order["total"]),
        "lineas": [{**{k: v for k, v in x.items() if k not in ("precio_original", "precio_unitario",
                                                                "descuento_pct")},
                    "precio_original": dinero(x["precio_original"]),
                    "precio_unitario": dinero(x["precio_unitario"]),
                    "descuento_pct": float(x["descuento_pct"]),
                    "importe": dinero(x["precio_unitario"] * x["cantidad"])} for x in lineas],
    }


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
    # Datos vivos del simulador (repartidor, ruta, llegada estimada). El código de
    # entrega solo se muestra al dueño del pedido.
    motor = simulador.motor_actual()
    state["sim"] = motor.seguimiento(zona, order_id, con_codigo=order["cliente_usuario_id"] == user["id"])         if motor else None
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
            cur.execute("""SELECT COUNT(*) AS pedidos, COALESCE(SUM(total),0) AS ventas,
                                  COALESCE(SUM(descuento_total),0) AS descuentos,
                                  COUNT(*) FILTER (WHERE descuento_total > 0) AS con_descuento
                           FROM pedidos WHERE estado <> 'cancelado'""")
            row = cur.fetchone()
            cur.execute("SELECT COUNT(*) AS conexiones FROM pg_stat_activity WHERE datname=current_database()")
            row2 = cur.fetchone()
            cur.execute("SELECT pg_database_size(current_database()) AS bytes")
            row3 = cur.fetchone()
            result[zone] = {"pedidos": row["pedidos"],"ventas_simuladas":float(row["ventas"]),
                            "descuentos_otorgados": float(row["descuentos"]),
                            "pedidos_con_descuento": row["con_descuento"],
                            "conexiones":row2["conexiones"],"almacenamiento_bytes":row3["bytes"]}
    return result


# --------------------------------------------------------------- promociones (RBAC)
@app.get("/v1/admin/promotions")
def admin_promotions(user: dict = Depends(require_admin)):
    return {"promotions": promos.listar("centro"), "alineacion": alineacion.revisar(aplicar=False)}


@app.post("/v1/admin/promotions/reconciliar")
def reconcile_promotions(user: dict = Depends(require_admin)):
    """Copia la versión vigente de cada promoción a las zonas atrasadas (también ocurre solo)."""
    resultado = alineacion.revisar(aplicar=True)
    registrar("promociones_reconciliacion_manual", usuario_id=user["id"],
              corregidas=resultado["corregidas"], alineadas=resultado["alineadas"])
    return resultado


def _completar_parcial(codigo: str, exc: promos.PromocionParcialError) -> dict:
    """Una zona no confirmó: se intenta alinear de inmediato; si sigue caída, queda al vigilante."""
    registrar("promocion_parcial", codigo=codigo, detalle=str(exc))
    if not alineacion.revisar(aplicar=True)["alineadas"]:
        raise exc
    return next(p for p in promos.listar("centro") if p["codigo"] == codigo)


def _guardar_promocion(body: PromotionInput, user: dict, crear: bool) -> dict:
    try:
        try:
            promo = promos.guardar(body.codigo, body.nombre.strip(), body.porcentaje, body.inicio, body.fin,
                                   body.activa, body.categoria, body.sku, crear=crear)
        except promos.PromocionParcialError as exc:
            promo = _completar_parcial(body.codigo, exc)
    except promos.PromocionError as exc:
        raise HTTPException(exc.status, str(exc)) from None
    except PrecioInvalidoError as exc:
        raise HTTPException(422, str(exc)) from None
    # Bitácora de seguridad: quién y qué cambió (sin datos personales).
    registrar("promocion_creada" if crear else "promocion_modificada", usuario_id=user["id"],
              codigo=promo["codigo"], porcentaje=promo["porcentaje"], activa=promo["activa"])
    return promo


@app.post("/v1/admin/promotions", status_code=201)
def create_promotion(body: PromotionInput, user: dict = Depends(require_admin)):
    return _guardar_promocion(body, user, crear=True)


@app.put("/v1/admin/promotions/{codigo}")
def update_promotion(codigo: str, body: PromotionInput, user: dict = Depends(require_admin)):
    if codigo != body.codigo:
        raise HTTPException(422, "El código no se puede cambiar")
    return _guardar_promocion(body, user, crear=False)


@app.patch("/v1/admin/promotions/{codigo}")
def toggle_promotion(codigo: str, body: PromotionStateInput, user: dict = Depends(require_admin)):
    try:
        alineacion.revisar(aplicar=True)   # se cambia el estado sobre la versión vigente
        try:
            promo = promos.cambiar_estado(codigo, body.activa)
        except promos.PromocionParcialError as exc:
            promo = _completar_parcial(codigo, exc)
    except promos.PromocionError as exc:
        raise HTTPException(exc.status, str(exc)) from None
    registrar("promocion_activada" if body.activa else "promocion_desactivada",
              usuario_id=user["id"], codigo=codigo)
    return promo

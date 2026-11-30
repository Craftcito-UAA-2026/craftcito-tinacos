"""Rutas de cliente, administración y repartidor.

Los roles provienen de la tabla usuarios en pg_centro: el cliente no elige
su propio rol en el formulario público. Las entregas continúan siendo
simulaciones; no se consulta GPS real.
"""
import uuid

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg.types.json import Jsonb

from app.auth import (
    current_user, hash_password, require_admin, require_driver,
)
from app.config import ZONES
from app.db import connect
from app.schemas import (
    AssignDeliveryInput, DeliveryProgressInput, DriverCreateInput, Zone,
)

router = APIRouter()


@router.get("/v1/auth/me")
def my_profile(user: dict = Depends(current_user)):
    return {
        "id": user["id"], "nombre": user["nombre"],
        "email": user["email"], "role": user["rol"],
    }


@router.post("/v1/admin/drivers", status_code=201)
def create_driver(
    body: DriverCreateInput, admin: dict = Depends(require_admin),
):
    """Solo admin crea cuentas repartidor; no existe autorregistro privilegiado."""
    try:
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute(
                """INSERT INTO usuarios(nombre,email,password_hash,rol)
                   VALUES (%s,%s,%s,'repartidor')
                   RETURNING id,nombre,email,rol""",
                (body.nombre.strip(), str(body.email).lower(),
                 hash_password(body.password)),
            )
            driver = cur.fetchone()
    except psycopg.errors.UniqueViolation:
        raise HTTPException(409, "El correo ya está registrado") from None
    return {"id": driver["id"], "nombre": driver["nombre"],
            "email": driver["email"], "role": driver["rol"]}


@router.get("/v1/admin/drivers")
def list_drivers(admin: dict = Depends(require_admin)):
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute(
            """SELECT id,nombre,email FROM usuarios WHERE rol='repartidor'
               ORDER BY nombre,id"""
        )
        return {"drivers": cur.fetchall()}


@router.get("/v1/admin/overview")
def admin_overview(admin: dict = Depends(require_admin)):
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute(
            """SELECT rol,COUNT(*) AS total FROM usuarios
               GROUP BY rol ORDER BY rol"""
        )
        users = {row["rol"]: row["total"] for row in cur.fetchall()}
    zones = {}
    for zona in ZONES:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute(
                """SELECT COUNT(*) AS pedidos,
                          COALESCE(SUM(total),0) AS ventas_simuladas
                   FROM pedidos"""
            )
            pedidos = cur.fetchone()
            cur.execute(
                """SELECT COUNT(*) AS pendientes FROM entregas
                   WHERE estado != 'entregado'"""
            )
            pendientes = cur.fetchone()["pendientes"]
            cur.execute("SELECT COUNT(*) AS productos FROM productos WHERE activo")
            productos = cur.fetchone()["productos"]
        zones[zona] = {
            "pedidos": pedidos["pedidos"],
            "ventas_simuladas": float(pedidos["ventas_simuladas"]),
            "entregas_pendientes": pendientes,
            "productos": productos,
        }
    return {"usuarios_por_rol": users, "zonas": zones, "simulation": True}


@router.get("/v1/admin/orders")
def admin_orders(
    zona: Zone | None = None,
    limit: int = Query(default=50, ge=1, le=100),
    admin: dict = Depends(require_admin),
):
    """Últimos pedidos por zona; máximo 100 por zona en este MVP."""
    result = []
    for zone in [zona] if zona else ZONES:
        with connect(zone) as conn, conn.cursor() as cur:
            cur.execute(
                """SELECT p.id,p.zona,p.cliente_usuario_id,p.total,p.estado,
                          p.creado_en,e.estado AS estado_entrega,
                          e.repartidor_usuario_id
                   FROM pedidos p
                   LEFT JOIN entregas e ON e.pedido_id=p.id
                   ORDER BY p.creado_en DESC,p.id DESC LIMIT %s""",
                (limit,),
            )
            for row in cur.fetchall():
                result.append({**row, "total": float(row["total"])})
    users = {}
    ids = sorted({row["cliente_usuario_id"] for row in result})
    if ids:
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute(
                "SELECT id,nombre,email FROM usuarios WHERE id=ANY(%s)", (ids,)
            )
            users = {row["id"]: row for row in cur.fetchall()}
    for order in result:
        buyer = users.get(order["cliente_usuario_id"])
        order["cliente_nombre"] = buyer["nombre"] if buyer else "No disponible"
        order["cliente_email"] = buyer["email"] if buyer else None
    result.sort(key=lambda row: row["creado_en"], reverse=True)
    return {"orders": result, "limit_per_zone": limit}


@router.post("/v1/admin/orders/{zona}/{order_id}/assign")
def assign_driver(
    zona: Zone, order_id: int, body: AssignDeliveryInput,
    admin: dict = Depends(require_admin),
):
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute(
            """SELECT id FROM usuarios
               WHERE id=%s AND rol='repartidor'""",
            (body.repartidor_usuario_id,),
        )
        if not cur.fetchone():
            raise HTTPException(404, "Repartidor inexistente o inactivo")

    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute(
            """SELECT p.estado AS pedido_estado,e.estado,
                      e.repartidor_usuario_id
               FROM pedidos p JOIN entregas e ON e.pedido_id=p.id
               WHERE p.id=%s FOR UPDATE OF e""",
            (order_id,),
        )
        order = cur.fetchone()
        if not order:
            raise HTTPException(404, "Entrega no encontrada")
        if order["pedido_estado"] != "confirmado":
            raise HTTPException(409, "No se puede asignar este pedido")
        if order["repartidor_usuario_id"] is not None:
            raise HTTPException(409, "Este pedido ya tiene repartidor asignado")
        cur.execute(
            """UPDATE entregas SET repartidor_usuario_id=%s,
                   estado='asignado',actualizado_en=now()
               WHERE pedido_id=%s""",
            (body.repartidor_usuario_id, order_id),
        )
    return {"zona": zona, "pedido_id": order_id,
            "repartidor_usuario_id": body.repartidor_usuario_id,
            "estado": "asignado", "simulation": True}


@router.get("/v1/driver/orders")
def driver_orders(driver: dict = Depends(require_driver)):
    result = []
    for zona in ZONES:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute(
                """SELECT p.id,p.zona,p.total,p.estado AS estado_pedido,
                          e.estado AS estado_entrega,p.creado_en
                   FROM entregas e JOIN pedidos p ON p.id=e.pedido_id
                   WHERE e.repartidor_usuario_id=%s
                   ORDER BY p.creado_en DESC LIMIT 100""",
                (driver["id"],),
            )
            result.extend({**row, "total": float(row["total"])}
                          for row in cur.fetchall())
    result.sort(key=lambda row: row["creado_en"], reverse=True)
    return {"orders": result, "simulation": True}


@router.post("/v1/driver/orders/{zona}/{order_id}/status")
def driver_update_order(
    zona: Zone, order_id: int, body: DeliveryProgressInput,
    driver: dict = Depends(require_driver),
):
    """Solo el repartidor asignado puede avanzar secuencialmente la entrega."""
    progression = ["asignado", "aceptado", "recogido", "en_ruta", "entregado"]
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute(
            """SELECT e.estado,e.repartidor_usuario_id,p.estado AS pedido_estado
               FROM entregas e JOIN pedidos p ON p.id=e.pedido_id
               WHERE e.pedido_id=%s FOR UPDATE OF e""",
            (order_id,),
        )
        row = cur.fetchone()
        if not row or row["repartidor_usuario_id"] != driver["id"]:
            raise HTTPException(404, "No tienes asignada esta entrega")
        if row["pedido_estado"] != "confirmado":
            raise HTTPException(409, "El pedido ya no admite cambios")
        try:
            next_stage = progression[progression.index(row["estado"]) + 1]
        except (ValueError, IndexError):
            raise HTTPException(409, "La entrega no admite esa transición") from None
        if body.estado != next_stage:
            raise HTTPException(
                409, f"La siguiente etapa válida es: {next_stage}"
            )
        cur.execute(
            """UPDATE entregas SET estado=%s,actualizado_en=now()
               WHERE pedido_id=%s""", (body.estado, order_id),
        )
        if body.estado == "entregado":
            cur.execute("UPDATE pedidos SET estado='entregado' WHERE id=%s",
                        (order_id,))
        event = {
            "event_id": str(uuid.uuid4()),
            "order_id": order_id,
            "zone": zona,
            "driver_user_id": driver["id"],
            "stage": body.estado,
            "simulated": True,
        }
        cur.execute(
            "INSERT INTO eventos_outbox(tipo,payload) VALUES (%s,%s)",
            ("entrega_actualizada", Jsonb(event)),
        )
    return {"zona": zona, "pedido_id": order_id,
            "estado": body.estado, "simulation": True}

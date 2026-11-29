"""Registro transaccional de pedidos, compartido por la tienda y el simulador.

Todo ocurre en una sola transacción del fragmento de la zona: pedido, líneas
(el trigger descuenta existencias), entrega con destino y código, pago simulado
y evento outbox. Si algo falla se revierte completo.
"""
from __future__ import annotations

import secrets
import uuid
from decimal import Decimal

import psycopg
from psycopg.types.json import Jsonb

from app.db import connect
from app.domain import calcular_total


class PedidoError(Exception):
    """Error de negocio con el código HTTP que le corresponde."""

    def __init__(self, status: int, mensaje: str) -> None:
        super().__init__(mensaje)
        self.status = status


def nuevo_codigo() -> str:
    """Código de entrega de 4 dígitos que el cliente dicta al repartidor."""
    return f"{secrets.randbelow(9000) + 1000}"


def registrar_pedido(zona: str, sucursal_id: int, items: list[tuple[int, int]],
                     cliente_id: int, destino_nodo: int | None = None) -> dict:
    ids = [producto for producto, _ in items]
    if len(ids) != len(set(ids)):
        raise PedidoError(422, "No repitas productos; agrupa cantidades")
    codigo = nuevo_codigo()
    try:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("SELECT id FROM sucursales WHERE id=%s AND zona=%s", (sucursal_id, zona))
            if not cur.fetchone():
                raise PedidoError(404, "Sucursal inexistente para la zona")
            lineas = []
            for producto_id, cantidad in items:
                cur.execute("SELECT precio FROM productos WHERE id=%s AND activo=TRUE", (producto_id,))
                fila = cur.fetchone()
                if not fila:
                    raise PedidoError(404, f"Producto {producto_id} inexistente")
                lineas.append((Decimal(fila["precio"]), cantidad))
            total = calcular_total(lineas)
            cur.execute("""INSERT INTO pedidos(cliente_usuario_id,sucursal_id,zona,total)
                           VALUES (%s,%s,%s,%s) RETURNING id,creado_en""",
                        (cliente_id, sucursal_id, zona, total))
            pedido = cur.fetchone()
            for (producto_id, cantidad), (precio, _) in zip(items, lineas, strict=True):
                # El TRIGGER descuenta existencias; si no alcanzan, se revierte TODO.
                cur.execute("""INSERT INTO detalle_pedido(pedido_id,producto_id,cantidad,precio_unitario)
                               VALUES (%s,%s,%s,%s)""", (pedido["id"], producto_id, cantidad, precio))
            cur.execute("""INSERT INTO entregas(pedido_id,destino_nodo,codigo_entrega)
                           VALUES (%s,%s,%s)""", (pedido["id"], destino_nodo, codigo))
            cur.execute("INSERT INTO pagos_simulados(pedido_id) VALUES (%s)", (pedido["id"],))
            evento = {"event_id": str(uuid.uuid4()), "order_id": pedido["id"], "zone": zona,
                      "total": float(total), "simulated": True,
                      "created_at": pedido["creado_en"].isoformat()}
            cur.execute("INSERT INTO eventos_outbox(tipo,payload) VALUES (%s,%s)",
                        ("pedido_confirmado", Jsonb(evento)))
    except psycopg.Error as exc:
        if exc.sqlstate in ("P0001", "23514"):
            raise PedidoError(409, "Stock insuficiente; no se registró ningún pedido") from None
        raise
    return {"id": pedido["id"], "zona": zona, "total": float(total), "codigo_entrega": codigo}


def cancelar_pedido(zona: str, pedido_id: int, cliente_id: int) -> None:
    """El cliente cancela mientras nadie ha aceptado; se devuelven las existencias."""
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("""SELECT p.cliente_usuario_id,p.estado,p.sucursal_id,e.estado AS entrega,
                              e.repartidor_usuario_id
                       FROM pedidos p JOIN entregas e ON e.pedido_id=p.id
                       WHERE p.id=%s FOR UPDATE OF p,e""", (pedido_id,))
        fila = cur.fetchone()
        if not fila or fila["cliente_usuario_id"] != cliente_id:
            raise PedidoError(404, "Pedido no encontrado")
        if fila["estado"] != "confirmado" or fila["entrega"] != "sin_asignar" \
                or fila["repartidor_usuario_id"] is not None:
            raise PedidoError(409, "El pedido ya fue tomado por un repartidor y no se puede cancelar")
        cur.execute("SELECT producto_id,cantidad FROM detalle_pedido WHERE pedido_id=%s", (pedido_id,))
        for linea in cur.fetchall():
            cur.execute("""UPDATE inventario_sucursal SET existencias=existencias+%s
                           WHERE sucursal_id=%s AND producto_id=%s""",
                        (linea["cantidad"], fila["sucursal_id"], linea["producto_id"]))
            cur.execute("""INSERT INTO movimientos_inventario(sucursal_id,producto_id,pedido_id,variacion)
                           VALUES (%s,%s,%s,%s)""",
                        (fila["sucursal_id"], linea["producto_id"], pedido_id, linea["cantidad"]))
        cur.execute("UPDATE pedidos SET estado='cancelado' WHERE id=%s", (pedido_id,))
        cur.execute("UPDATE entregas SET estado='cancelado',actualizado_en=now() WHERE pedido_id=%s",
                    (pedido_id,))
        cur.execute("INSERT INTO eventos_outbox(tipo,payload) VALUES (%s,%s)",
                    ("pedido_cancelado", Jsonb({"event_id": str(uuid.uuid4()), "order_id": pedido_id,
                                                "zone": zona, "simulated": True})))

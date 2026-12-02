"""Cotización y registro transaccional de pedidos, compartidos por la tienda y el simulador.

- ``cotizar_pedido``: vista previa de solo lectura (transacción READ ONLY). No crea pedidos,
  no descuenta inventario, no registra movimientos, ventas, entregas ni eventos.
- ``registrar_pedido``: confirma. Todo ocurre en UNA transacción del fragmento de la zona:
  se recalculan precios y promociones con la misma función que la cotización, se inserta
  el pedido, las líneas (el trigger descuenta existencias y es la autoridad final), la
  entrega, el pago simulado y el evento outbox. Si algo falla se revierte completo.
- Idempotencia: con ``clave`` (por cliente) un reintento devuelve el mismo pedido.
- Si el total cambió respecto del que vio el cliente (``total_esperado``) no se registra
  nada y se devuelve la cotización nueva para pedir otra confirmación.
"""
from __future__ import annotations

import secrets
import uuid
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation

import psycopg
from psycopg.types.json import Jsonb

from app.db import connect
from app.precios import LineaCotizada, Totales, cotizar_linea, dinero, mejor_promocion, totales
from app.promociones import vigentes

ENVIO = Decimal("0.00")  # Envío sin costo en la demo (entregas simuladas).


class PedidoError(Exception):
    """Error de negocio con el código HTTP que le corresponde."""

    def __init__(self, status: int, mensaje: str, detalle: dict | None = None) -> None:
        super().__init__(mensaje)
        self.status = status
        self.detalle = detalle


class CotizacionCambiadaError(PedidoError):
    """Los precios o promociones cambiaron desde la vista previa."""

    def __init__(self, cotizacion: dict) -> None:
        super().__init__(409, "Los precios o descuentos cambiaron. Revisa y confirma de nuevo.",
                         {"codigo": "cotizacion_cambiada", "cotizacion": cotizacion})


def nuevo_codigo() -> str:
    """Código de entrega de 4 dígitos que el cliente dicta al repartidor."""
    return f"{secrets.randbelow(9000) + 1000}"


def _validar_items(items: list[tuple[int, int]]) -> None:
    if not items:
        raise PedidoError(422, "El carrito está vacío")
    ids = [producto for producto, _ in items]
    if len(ids) != len(set(ids)):
        raise PedidoError(422, "No repitas productos; agrupa cantidades")
    if any(cantidad <= 0 for _, cantidad in items):
        raise PedidoError(422, "Cantidades positivas obligatorias")


def _cotizar(cur, zona: str, sucursal_id: int, items: list[tuple[int, int]],
             ahora: datetime) -> tuple[dict, list[LineaCotizada], Totales]:
    cur.execute("SELECT id, nombre FROM sucursales WHERE id=%s AND zona=%s", (sucursal_id, zona))
    sucursal = cur.fetchone()
    if not sucursal:
        raise PedidoError(404, "Sucursal inexistente para la zona")
    ids = [producto for producto, _ in items]
    cur.execute("""SELECT p.id, p.sku, p.nombre, p.precio, p.imagen, c.nombre AS categoria,
                          COALESCE(i.existencias, 0) AS existencias
                   FROM productos p JOIN categorias c ON c.id = p.categoria_id
                   LEFT JOIN inventario_sucursal i ON i.producto_id = p.id AND i.sucursal_id = %s
                   WHERE p.activo AND p.id = ANY(%s)""", (sucursal_id, ids))
    productos = {fila["id"]: fila for fila in cur.fetchall()}
    faltan = [pid for pid in ids if pid not in productos]
    if faltan:
        raise PedidoError(404, f"Producto {faltan[0]} inexistente o inactivo")
    promociones = vigentes(cur, ahora)
    lineas = []
    for producto_id, cantidad in items:
        f = productos[producto_id]
        promo = mejor_promocion(promociones, f["sku"], f["categoria"], ahora)
        lineas.append(cotizar_linea(producto_id, f["sku"], f["nombre"], f["categoria"], f["imagen"],
                                    Decimal(f["precio"]), cantidad, f["existencias"], promo))
    return sucursal, lineas, totales(lineas, ENVIO)


def _porcentaje(pct: Decimal) -> str:
    """'10', '12.5' (sin notación científica ni ceros sobrantes)."""
    if not pct:
        return "0"
    return f"{pct.normalize():f}"


def serializar_cotizacion(zona: str, sucursal: dict, lineas: list[LineaCotizada], tot: Totales,
                          ahora: datetime) -> dict:
    return {
        "zona": zona, "sucursal_id": sucursal["id"], "sucursal": sucursal["nombre"],
        "moneda": "MXN", "calculado_en": ahora.isoformat(),
        "lineas": [{
            "producto_id": linea.producto_id, "sku": linea.sku, "nombre": linea.nombre,
            "categoria": linea.categoria, "imagen": linea.imagen, "cantidad": linea.cantidad,
            "precio_original": dinero(linea.precio_original),
            "precio_unitario": dinero(linea.precio_unitario),
            "descuento_pct": _porcentaje(linea.descuento_pct),
            "promocion": ({"codigo": linea.promocion_codigo, "nombre": linea.promocion_nombre}
                          if linea.promocion_codigo else None),
            "importe": dinero(linea.importe), "ahorro": dinero(linea.ahorro),
            "existencias": linea.existencias, "disponible": linea.disponible,
        } for linea in lineas],
        "subtotal": dinero(tot.subtotal), "descuento": dinero(tot.descuento),
        "envio": dinero(tot.envio), "total": dinero(tot.total),
        "disponible": all(linea.disponible for linea in lineas),
        "pago": "simulado", "simulation": True,
    }


def cotizar_pedido(zona: str, sucursal_id: int, items: list[tuple[int, int]]) -> dict:
    """Vista previa de solo lectura: ninguna escritura posible (READ ONLY)."""
    _validar_items(items)
    ahora = datetime.now(timezone.utc)
    with connect(zona) as conn, conn.cursor() as cur:
        cur.execute("SET TRANSACTION READ ONLY")
        sucursal, lineas, tot = _cotizar(cur, zona, sucursal_id, items, ahora)
        conn.rollback()
    return serializar_cotizacion(zona, sucursal, lineas, tot, ahora)


def _pedido_existente(cur, cliente_id: int, clave: str) -> dict | None:
    cur.execute("""SELECT p.id, p.total, p.subtotal, p.descuento_total, e.codigo_entrega
                   FROM pedidos p LEFT JOIN entregas e ON e.pedido_id = p.id
                   WHERE p.cliente_usuario_id=%s AND p.clave_idempotencia=%s""", (cliente_id, clave))
    return cur.fetchone()


def _respuesta_repetida(zona: str, fila: dict) -> dict:
    total = Decimal(fila["total"])
    return {"id": fila["id"], "zona": zona, "total": total,
            "subtotal": Decimal(fila["subtotal"] if fila["subtotal"] is not None else total),
            "descuento": Decimal(fila["descuento_total"]), "codigo_entrega": fila["codigo_entrega"],
            "repetido": True}


def registrar_pedido(zona: str, sucursal_id: int, items: list[tuple[int, int]],
                     cliente_id: int, destino_nodo: int | None = None, *,
                     total_esperado: str | None = None, clave: str | None = None) -> dict:
    """Confirma el pedido. La API pública exige ``total_esperado`` y ``clave`` (OrderInput); solo
    el simulador interno, que no tiene vista previa ni reintentos, los omite."""
    _validar_items(items)
    esperado = None
    if total_esperado is not None:
        try:
            esperado = Decimal(total_esperado)
        except InvalidOperation:
            raise PedidoError(422, "total_esperado inválido") from None
        if not esperado.is_finite() or esperado < 0:
            raise PedidoError(422, "total_esperado inválido")
    codigo = nuevo_codigo()
    ahora = datetime.now(timezone.utc)
    try:
        with connect(zona) as conn, conn.cursor() as cur:
            if clave:
                previo = _pedido_existente(cur, cliente_id, clave)
                if previo:
                    return _respuesta_repetida(zona, previo)
            sucursal, lineas, tot = _cotizar(cur, zona, sucursal_id, items, ahora)
            if esperado is not None and esperado != tot.total:
                raise CotizacionCambiadaError(serializar_cotizacion(zona, sucursal, lineas, tot, ahora))
            sin_stock = [linea for linea in lineas if not linea.disponible]
            if sin_stock:
                linea = sin_stock[0]
                raise PedidoError(409, f"Stock insuficiente: {linea.nombre} (quedan {linea.existencias}). "
                                       "No se registró ningún pedido",
                                  {"codigo": "stock_insuficiente", "producto_id": linea.producto_id,
                                   "existencias": linea.existencias})
            cur.execute("""INSERT INTO pedidos(cliente_usuario_id,sucursal_id,zona,total,subtotal,
                                               descuento_total,clave_idempotencia)
                           VALUES (%s,%s,%s,%s,%s,%s,%s) RETURNING id,creado_en""",
                        (cliente_id, sucursal_id, zona, tot.total, tot.subtotal, tot.descuento, clave))
            pedido = cur.fetchone()
            for linea in lineas:
                # El TRIGGER descuenta existencias; si no alcanzan (carrera), se revierte TODO.
                cur.execute("""INSERT INTO detalle_pedido(pedido_id,producto_id,cantidad,precio_unitario,
                                                          precio_original,descuento_pct,promocion_codigo)
                               VALUES (%s,%s,%s,%s,%s,%s,%s)""",
                            (pedido["id"], linea.producto_id, linea.cantidad, linea.precio_unitario,
                             linea.precio_original, linea.descuento_pct, linea.promocion_codigo))
            cur.execute("""INSERT INTO entregas(pedido_id,destino_nodo,codigo_entrega)
                           VALUES (%s,%s,%s)""", (pedido["id"], destino_nodo, codigo))
            cur.execute("INSERT INTO pagos_simulados(pedido_id) VALUES (%s)", (pedido["id"],))
            evento = {"event_id": str(uuid.uuid4()), "order_id": pedido["id"], "zone": zona,
                      "total": float(tot.total), "subtotal": float(tot.subtotal),
                      "descuento": float(tot.descuento),
                      "promociones": sorted({linea.promocion_codigo for linea in lineas
                                             if linea.promocion_codigo}),
                      "lineas": [{"sku": linea.sku, "cantidad": linea.cantidad,
                                  "precio_original": float(linea.precio_original),
                                  "precio_unitario": float(linea.precio_unitario),
                                  "descuento_pct": float(linea.descuento_pct)} for linea in lineas],
                      "simulated": True, "created_at": pedido["creado_en"].isoformat()}
            cur.execute("INSERT INTO eventos_outbox(tipo,payload) VALUES (%s,%s)",
                        ("pedido_confirmado", Jsonb(evento)))
    except psycopg.errors.UniqueViolation:
        # Dos confirmaciones simultáneas con la misma clave: gana una, la otra la devuelve.
        if not clave:
            raise
        with connect(zona) as conn, conn.cursor() as cur:
            previo = _pedido_existente(cur, cliente_id, clave)
        if previo:
            return _respuesta_repetida(zona, previo)
        raise
    except psycopg.Error as exc:
        if exc.sqlstate in ("P0001", "23514"):
            raise PedidoError(409, "Stock insuficiente; no se registró ningún pedido",
                              {"codigo": "stock_insuficiente"}) from None
        raise
    return {"id": pedido["id"], "zona": zona, "total": tot.total, "subtotal": tot.subtotal,
            "descuento": tot.descuento, "codigo_entrega": codigo, "repetido": False,
            "lineas": lineas}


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

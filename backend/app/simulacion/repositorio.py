"""Acceso a PostgreSQL para el motor del simulador (tres fragmentos + usuarios en centro)."""
from __future__ import annotations

import random
import uuid

from psycopg.types.json import Jsonb

from app.config import ZONES
from app.db import connect
from app.pedidos import PedidoError, nuevo_codigo, registrar_pedido

DOMINIO_SIM = "@sim.craftcito.local"
# Repartidores ficticios (nombres del equipo, como en el prototipo): correo, nombre, color, placa.
BOTS = [
    ("luis.noe" + DOMINIO_SIM, "Luis Noé", "#E5571F", "AGS-214"),
    ("salvador" + DOMINIO_SIM, "Salvador", "#7A4FD1", "AGS-377"),
    ("omar.ali" + DOMINIO_SIM, "Omar Ali", "#0A8F6A", "AGS-905"),
    ("uriel" + DOMINIO_SIM, "Uriel", "#C23A8A", "AGS-142"),
]
CLIENTE_DEMO = ("cliente.demo" + DOMINIO_SIM, "Cliente demo (simulación)")
_ESTILO_BOT = {email: (color, placa) for email, _, color, placa in BOTS}
ETAPAS_ACTIVAS = ("sin_asignar", "aceptado", "recogido", "en_ruta")


def _evento(cur, zona: str, pedido_id: int, usuario_id: int, etapa: str) -> None:
    cur.execute("INSERT INTO eventos_outbox(tipo,payload) VALUES (%s,%s)",
                ("entrega_actualizada", Jsonb({
                    "event_id": str(uuid.uuid4()), "order_id": pedido_id, "zone": zona,
                    "driver_user_id": usuario_id, "stage": etapa, "simulated": True})))


class RepositorioPostgres:
    """Implementa el protocolo `Repositorio` del motor sobre los fragmentos reales."""

    def __init__(self, horas_recientes: int = 12) -> None:
        self.horas = horas_recientes
        # Solo elige productos de demostración; no es criptografía.
        self.rng = random.Random()  # nosec B311

    def repartidores(self) -> list[dict]:
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute("SELECT id,nombre,email FROM usuarios WHERE rol='repartidor' ORDER BY id")
            filas = cur.fetchall()
        resultado = []
        for f in filas:
            bot = f["email"].endswith(DOMINIO_SIM)
            color, placa = _ESTILO_BOT.get(f["email"], (None, None))
            resultado.append({"id": f["id"], "nombre": f["nombre"], "bot": bot,
                              "color": color, "placa": placa})
        return resultado

    def pedidos_pendientes(self) -> list[dict]:
        """Pedidos reales recientes cuya entrega no ha terminado (excluye la carga sintética)."""
        pedidos: list[dict] = []
        for zona in ZONES:
            with connect(zona) as conn, conn.cursor() as cur:
                cur.execute(
                    """SELECT p.id,p.cliente_usuario_id,p.total,e.estado AS estado_entrega,
                              e.repartidor_usuario_id,e.destino_nodo,e.codigo_entrega
                       FROM pedidos p JOIN entregas e ON e.pedido_id=p.id
                       WHERE p.cliente_usuario_id<>0 AND p.estado='confirmado'
                         AND p.creado_en > now() - make_interval(hours => %s)
                         AND e.estado = ANY(%s)
                       ORDER BY p.id LIMIT 200""", (self.horas, list(ETAPAS_ACTIVAS)))
                filas = cur.fetchall()
                if not filas:
                    continue
                ids = [f["id"] for f in filas]
                cur.execute("""SELECT d.pedido_id,d.cantidad,pr.nombre FROM detalle_pedido d
                               JOIN productos pr ON pr.id=d.producto_id
                               WHERE d.pedido_id=ANY(%s) ORDER BY d.id""", (ids,))
                articulos: dict[int, list[str]] = {}
                for d in cur.fetchall():
                    articulos.setdefault(d["pedido_id"], []).append(f"{d['cantidad']}× {d['nombre']}")
                for f in filas:
                    if not f["codigo_entrega"]:
                        # Pedidos anteriores al simulador: se les asigna código una sola vez.
                        f["codigo_entrega"] = nuevo_codigo()
                        cur.execute("""UPDATE entregas SET codigo_entrega=%s
                                       WHERE pedido_id=%s AND codigo_entrega IS NULL""",
                                    (f["codigo_entrega"], f["id"]))
                    pedidos.append({**f, "zona": zona, "articulos": articulos.get(f["id"], [])})
        clientes = sorted({p["cliente_usuario_id"] for p in pedidos})
        if clientes:
            with connect("centro") as conn, conn.cursor() as cur:
                cur.execute("SELECT id,nombre FROM usuarios WHERE id=ANY(%s)", (clientes,))
                nombres = {f["id"]: f["nombre"] for f in cur.fetchall()}
            for p in pedidos:
                p["cliente"] = nombres.get(p["cliente_usuario_id"], "Cliente")
        return pedidos

    def asignar(self, zona: str, pedido_id: int, usuario_id: int) -> bool:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("""UPDATE entregas SET repartidor_usuario_id=%s,estado='aceptado',actualizado_en=now()
                           WHERE pedido_id=%s AND repartidor_usuario_id IS NULL AND estado='sin_asignar'""",
                        (usuario_id, pedido_id))
            if cur.rowcount != 1:
                return False
            _evento(cur, zona, pedido_id, usuario_id, "aceptado")
            return True

    def cambiar_etapa(self, zona: str, pedido_id: int, etapa: str) -> None:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("""UPDATE entregas SET estado=%s,actualizado_en=now()
                           WHERE pedido_id=%s RETURNING repartidor_usuario_id""", (etapa, pedido_id))
            fila = cur.fetchone()
            if fila:
                _evento(cur, zona, pedido_id, fila["repartidor_usuario_id"], etapa)

    def entregar(self, zona: str, pedido_id: int, usuario_id: int) -> None:
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("""UPDATE entregas SET estado='entregado',actualizado_en=now()
                           WHERE pedido_id=%s AND repartidor_usuario_id=%s""", (pedido_id, usuario_id))
            cur.execute("UPDATE pedidos SET estado='entregado' WHERE id=%s AND estado='confirmado'",
                        (pedido_id,))
            _evento(cur, zona, pedido_id, usuario_id, "entregado")

    def crear_pedido_demo(self, zona: str, destino: int) -> dict | None:
        """Pedido real del cliente demo con 1–2 productos que sí tengan existencias."""
        with connect("centro") as conn, conn.cursor() as cur:
            cur.execute("SELECT id FROM usuarios WHERE email=%s", (CLIENTE_DEMO[0],))
            cliente = cur.fetchone()
        if not cliente:
            return None
        with connect(zona) as conn, conn.cursor() as cur:
            cur.execute("""SELECT i.sucursal_id,i.producto_id,i.existencias FROM inventario_sucursal i
                           JOIN productos p ON p.id=i.producto_id AND p.activo
                           JOIN sucursales s ON s.id=i.sucursal_id AND s.zona=%s
                           WHERE i.existencias >= 3""", (zona,))
            opciones = cur.fetchall()
        if not opciones:
            return None
        sucursal = opciones[0]["sucursal_id"]
        opciones = [o for o in opciones if o["sucursal_id"] == sucursal]
        elegidos = self.rng.sample(opciones, k=min(len(opciones), self.rng.choice([1, 1, 2])))
        try:
            return registrar_pedido(zona, sucursal, [(o["producto_id"], 1) for o in elegidos],
                                    cliente["id"], destino)
        except PedidoError:
            return None

"""Motor del simulador: repartidores ficticios que se mueven por el mapa esquemático.

- Los pedidos reales (cualquier zona) con entrega `sin_asignar` se ofrecen al
  repartidor en línea más cercano; tiene 20 s para aceptar o pasa al siguiente.
- Cada cambio de etapa se guarda en `entregas` de su fragmento: aceptado →
  recogido → en_ruta → entregado (con código de entrega de 4 dígitos).
- Posiciones, velocidades y rutas son simuladas: no hay GPS.

El acceso a datos está en un repositorio inyectable para poder probar el motor
sin base de datos. Toda la lógica corre bajo un candado; las escrituras a la BD
se encolan y se aplican fuera del candado.
"""
from __future__ import annotations

import math
import random
import threading
import time
from collections import deque
from dataclasses import dataclass, field
from datetime import datetime
from typing import Protocol

from app.simulacion import mapa

VEL_UNIDADES = 30 / 3.6 / mapa.METROS_POR_UNIDAD  # 30 km/h en unidades por segundo simulado
VEL_PASEO = 0.3                                    # paseo lento cuando esperan pedidos
OFERTA_SEGUNDOS = 20                                # tiempo real para responder una oferta
CARGA_SEGUNDOS = 2.5                                # tiempo real cargando en la sucursal
PUERTA_SEGUNDOS = 1.2                               # los bots esperan esto antes de entregar
ACTIVOS = ("buscando", "a_sucursal", "cargando", "en_camino", "en_puerta")
ESTADOS = {
    "buscando": "Buscando repartidor",
    "a_sucursal": "El repartidor va a la sucursal",
    "cargando": "Cargando tu pedido",
    "en_camino": "En camino",
    "en_puerta": "Llegó a tu esquina",
    "entregado": "Entregado",
    "cancelado": "Cancelado",
}
# Etapa del motor → valor guardado en entregas.estado
ESTADO_BD = {"a_sucursal": "aceptado", "cargando": "aceptado", "en_camino": "en_ruta",
             "en_puerta": "en_ruta", "entregado": "entregado"}
COLORES = ("#E5571F", "#7A4FD1", "#0A8F6A", "#C23A8A", "#1F6FD1", "#B7791F")


class Repositorio(Protocol):
    """Lo que el motor necesita de la base de datos."""

    def repartidores(self) -> list[dict]: ...
    def pedidos_pendientes(self) -> list[dict]: ...
    def asignar(self, zona: str, pedido_id: int, usuario_id: int) -> bool: ...
    def cambiar_etapa(self, zona: str, pedido_id: int, etapa: str) -> None: ...
    def entregar(self, zona: str, pedido_id: int, usuario_id: int) -> None: ...
    def crear_pedido_demo(self, zona: str, destino: int) -> dict | None: ...


@dataclass
class Repartidor:
    usuario_id: int
    nombre: str
    color: str
    placa: str
    bot: bool
    en_linea: bool
    x: float
    y: float
    nodo: int
    previo: int | None = None
    trayecto: mapa.Trayecto | None = None
    s: float = 0.0
    angulo: float = 0.0
    trabajo: dict | None = None   # {clave, fase, hasta}
    oferta: dict | None = None    # {clave, expira, bot_en, a_sucursal, vista_previa}
    auto_aceptar: bool = False
    entregas: int = 0
    ganancia: int = 0


@dataclass
class PedidoSim:
    zona: str
    pedido_id: int
    cliente_id: int
    cliente: str
    total: float
    articulos: list[str]
    destino: int
    codigo: str
    creado_sim: float
    estado: str = "buscando"
    repartidor_id: int | None = None
    oferta_a: int | None = None
    rechazados: set[int] = field(default_factory=set)
    siguiente_intento: float = 0.0
    largo_tramo: float = 0.0
    pago_repartidor: int = 0
    entregado_sim: float | None = None

    @property
    def clave(self) -> tuple[str, int]:
        return self.zona, self.pedido_id

    @property
    def sucursal(self) -> int:
        return mapa.SUCURSALES[self.zona]["nodo"]


def destino_por_defecto(pedido_id: int) -> int:
    """Esquina determinista (distinta de las sucursales) para pedidos sin destino."""
    libres = [n.id for n in mapa.NODOS if n.id not in mapa.NODOS_SUCURSAL]
    return libres[(pedido_id * 7919) % len(libres)]


class Motor:
    def __init__(self, repo: Repositorio, factor: int = 60, semilla: int | None = None,
                 reloj=time.monotonic) -> None:
        self.repo = repo
        self.factor = factor
        # Movimiento simulado; no es criptografía.
        self.rng = random.Random(semilla)  # nosec B311
        self.reloj = reloj
        self.rt = 0.0                      # segundos reales simulados por el motor
        ahora = datetime.now()
        self.reloj_sim = ahora.hour * 3600 + ahora.minute * 60 + ahora.second
        self.repartidores: dict[int, Repartidor] = {}
        self.pedidos: dict[tuple[str, int], PedidoSim] = {}
        self.bloqueados: set[int] = set()
        self.bots_aceptan = True
        self.pedidos_automaticos = False
        self.proximo_automatico = 30.0
        self.bitacora: deque = deque(maxlen=80)
        self.lock = threading.RLock()
        self._escrituras: list[tuple] = []
        self._escribir_lock = threading.Lock()
        self.ultima_sincronizacion = -math.inf
        self.ultimo_error: str | None = None

    # ------------------------------------------------------------------ utilidades
    def _log(self, mensaje: str) -> None:
        self.bitacora.appendleft({"hora": self.hora(), "mensaje": mensaje})

    def hora(self) -> str:
        s = int(self.reloj_sim)
        return f"{(s // 3600) % 24:02d}:{(s // 60) % 60:02d}"

    def _rep(self, usuario_id: int | None) -> Repartidor | None:
        return self.repartidores.get(usuario_id) if usuario_id is not None else None

    # ------------------------------------------------------------------ sincronización con la BD
    def sincronizar(self) -> None:
        """Lee repartidores y pedidos nuevos de PostgreSQL (se llama cada ~2 s)."""
        try:
            repartidores = self.repo.repartidores()
            pendientes = self.repo.pedidos_pendientes()
        except Exception as exc:  # la simulación sigue con lo que ya tiene en memoria
            self.ultimo_error = f"{type(exc).__name__}: {exc}"
            return
        self.ultimo_error = None
        with self.lock:
            for i, r in enumerate(repartidores):
                if r["id"] in self.repartidores:
                    self.repartidores[r["id"]].nombre = r["nombre"]
                    continue
                inicio = mapa.COLONIAS[i % len(mapa.COLONIAS)]["nodo"]
                nodo = mapa.NODOS[inicio]
                self.repartidores[r["id"]] = Repartidor(
                    usuario_id=r["id"], nombre=r["nombre"], color=r.get("color") or COLORES[i % len(COLORES)],
                    placa=r.get("placa") or f"AGS-{100 + (r['id'] * 37) % 900}", bot=bool(r.get("bot")),
                    en_linea=bool(r.get("bot")), x=nodo.x, y=nodo.y, nodo=inicio)
                if r.get("bot"):
                    self._log(f"{r['nombre']} se conectó")
            for p in pendientes:
                clave = (p["zona"], p["id"])
                if clave in self.pedidos:
                    continue
                self._incorporar(p)

    def _incorporar(self, p: dict) -> None:
        destino = p.get("destino_nodo")
        if destino is None or destino in mapa.NODOS_SUCURSAL or not 0 <= destino < len(mapa.NODOS):
            destino = destino_por_defecto(p["id"])
        pedido = PedidoSim(
            zona=p["zona"], pedido_id=p["id"], cliente_id=p["cliente_usuario_id"],
            cliente=p.get("cliente") or "Cliente", total=float(p["total"]),
            articulos=list(p.get("articulos") or []), destino=destino,
            codigo=p.get("codigo_entrega") or "0000", creado_sim=self.reloj_sim)
        pedido.largo_tramo = mapa.largo_ruta(pedido.sucursal, destino, self.bloqueados)
        km = pedido.largo_tramo * mapa.METROS_POR_UNIDAD * 1.25 / 1000
        pedido.pago_repartidor = round(25 + (30 + km * 7) * 0.6)
        self.pedidos[pedido.clave] = pedido
        etapa = p.get("estado_entrega")
        rep = self._rep(p.get("repartidor_usuario_id"))
        if etapa in ("aceptado", "recogido", "en_ruta") and rep and rep.bot and not rep.trabajo:
            # Reanudar tras reiniciar la API: el bot sale de la sucursal.
            pedido.repartidor_id = rep.usuario_id
            pedido.estado = "cargando"
            sucursal = mapa.NODOS[pedido.sucursal]
            rep.x, rep.y, rep.nodo, rep.trayecto, rep.en_linea = sucursal.x, sucursal.y, pedido.sucursal, None, True
            rep.trabajo = {"clave": pedido.clave, "fase": "cargando", "hasta": self.rt + CARGA_SEGUNDOS}
            self._log(f"Se reanudó {self._id(pedido)} con {rep.nombre}")
        elif etapa == "sin_asignar":
            self._log(f"{self._id(pedido)} llegó de {mapa.SUCURSALES[pedido.zona]['nombre']}")
        else:
            pedido.estado = "externo"   # asignado manualmente desde administración

    @staticmethod
    def _id(p: PedidoSim) -> str:
        return f"{p.zona[:1].upper()}-{p.pedido_id}"

    # ------------------------------------------------------------------ despacho
    def _siguiente_nodo(self, r: Repartidor) -> tuple[int, str | None]:
        if not r.trayecto:
            return r.nodo, None
        _, _, _, k = r.trayecto.posicion(r.s)
        if k + 1 < len(r.trayecto.puntos) and r.trayecto.puntos[k + 1].nodo is not None:
            return r.trayecto.puntos[k + 1].nodo, r.trayecto.nombres[k]
        return r.nodo, None

    def _despachar(self, p: PedidoSim) -> None:
        if p.estado != "buscando" or p.oferta_a is not None:
            return
        sucursal = mapa.NODOS[p.sucursal]
        candidatos = [r for r in self.repartidores.values()
                      if r.en_linea and not r.trabajo and not r.oferta and r.usuario_id not in p.rechazados
                      and (self.bots_aceptan or not r.bot)]
        if not candidatos:
            if p.rechazados:
                p.rechazados.clear()
            p.siguiente_intento = self.rt + 2
            return
        r = min(candidatos, key=lambda c: (c.bot, math.hypot(c.x - sucursal.x, c.y - sucursal.y)))
        nodo, nombre = self._siguiente_nodo(r)
        ida = mapa.trayecto_desde(r.x, r.y, nodo, p.sucursal, self.bloqueados, nombre)
        vuelta = mapa.trayecto_desde(sucursal.x, sucursal.y, p.sucursal, p.destino, self.bloqueados)
        vista = [(q.x, q.y) for q in (ida.puntos if ida else [])] + \
                [(q.x, q.y) for q in (vuelta.puntos[1:] if vuelta else [])]
        r.oferta = {"clave": p.clave, "expira": self.rt + OFERTA_SEGUNDOS,
                    "bot_en": self.rt + 2 + self.rng.random() * 3,
                    "a_sucursal": ida.total if ida else 0.0, "vista_previa": vista}
        p.oferta_a = r.usuario_id
        self._log(f"{self._id(p)} ofrecido a {r.nombre}")

    def _aceptar(self, r: Repartidor) -> bool:
        p = self.pedidos.get(r.oferta["clave"]) if r.oferta else None
        if not p or p.estado != "buscando":
            r.oferta = None
            return False
        nodo, nombre = self._siguiente_nodo(r)
        trayecto = mapa.trayecto_desde(r.x, r.y, nodo, p.sucursal, self.bloqueados, nombre)
        if trayecto is None:
            self._rechazar(r, "sin ruta")
            return False
        p.repartidor_id, p.oferta_a, p.estado = r.usuario_id, None, "a_sucursal"
        r.oferta = None
        r.trabajo = {"clave": p.clave, "fase": "a_sucursal"}
        r.trayecto, r.s, r.nodo = trayecto, 0.0, p.sucursal
        self._escrituras.append(("asignar", p.zona, p.pedido_id, r.usuario_id))
        self._log(f"{r.nombre} aceptó {self._id(p)} y va a {mapa.SUCURSALES[p.zona]['nombre']}")
        return True

    def _rechazar(self, r: Repartidor, motivo: str) -> None:
        p = self.pedidos.get(r.oferta["clave"]) if r.oferta else None
        if p:
            p.rechazados.add(r.usuario_id)
            p.oferta_a = None
            p.siguiente_intento = self.rt + 0.4
            self._log(f"{r.nombre} no tomó {self._id(p)} ({motivo})")
        r.oferta = None

    # ------------------------------------------------------------------ movimiento
    def _pasear(self, r: Repartidor) -> None:
        opciones = mapa.vecinos(r.nodo, self.bloqueados)
        if not opciones:
            return
        siguiente, k = self.rng.choice(opciones)
        if len(opciones) > 1 and siguiente == r.previo:
            siguiente, k = next((o for o in opciones if o[0] != r.previo), (siguiente, k))
        r.previo = r.nodo
        destino = mapa.NODOS[siguiente]
        r.trayecto = mapa.Trayecto([mapa.Punto(r.x, r.y), mapa.Punto(destino.x, destino.y, siguiente)],
                                   [mapa.TRAMOS[k].nombre])
        r.s, r.nodo = 0.0, siguiente

    def _avanzar(self, r: Repartidor, distancia: float) -> None:
        if not r.trayecto:
            self._pasear(r)
        if not r.trayecto:
            return
        r.s = min(r.s + distancia, r.trayecto.total)
        r.x, r.y, r.angulo, _ = r.trayecto.posicion(r.s)
        if r.s >= r.trayecto.total:
            self._llegar(r)

    def _llegar(self, r: Repartidor) -> None:
        if not r.trabajo:
            self._pasear(r)
            return
        p = self.pedidos[r.trabajo["clave"]]
        if r.trabajo["fase"] == "a_sucursal":
            r.trabajo.update(fase="cargando", hasta=self.rt + CARGA_SEGUNDOS)
            p.estado = "cargando"
            self._log(f"{r.nombre} llegó a {mapa.SUCURSALES[p.zona]['nombre']} y carga {self._id(p)}")
        elif r.trabajo["fase"] == "en_camino":
            r.trabajo.update(fase="en_puerta", puerta=self.rt + PUERTA_SEGUNDOS)
            p.estado = "en_puerta"
            self._log(f"{r.nombre} llegó con {self._id(p)}")

    def _salir_a_cliente(self, r: Repartidor) -> None:
        p = self.pedidos[r.trabajo["clave"]]
        sucursal = mapa.NODOS[p.sucursal]
        r.trabajo["fase"] = "en_camino"
        p.estado = "en_camino"
        r.trayecto = mapa.trayecto_desde(sucursal.x, sucursal.y, p.sucursal, p.destino, self.bloqueados)
        r.s, r.nodo = 0.0, p.destino
        self._escrituras.append(("etapa", p.zona, p.pedido_id, "recogido"))
        self._escrituras.append(("etapa", p.zona, p.pedido_id, "en_ruta"))
        self._log(f"{r.nombre} salió de {mapa.SUCURSALES[p.zona]['nombre']} con {self._id(p)}")

    def _entregar(self, r: Repartidor) -> None:
        p = self.pedidos[r.trabajo["clave"]]
        p.estado, p.entregado_sim = "entregado", self.reloj_sim
        r.entregas += 1
        r.ganancia += p.pago_repartidor
        r.trabajo, r.trayecto, r.nodo = None, None, p.destino
        self._escrituras.append(("entregar", p.zona, p.pedido_id, r.usuario_id))
        self._log(f"{self._id(p)} entregado por {r.nombre}")

    def _reencaminar(self, r: Repartidor) -> None:
        if not r.trabajo or r.trabajo["fase"] not in ("a_sucursal", "en_camino"):
            return
        p = self.pedidos[r.trabajo["clave"]]
        meta = p.sucursal if r.trabajo["fase"] == "a_sucursal" else p.destino
        nodo, nombre = self._siguiente_nodo(r)
        nuevo = mapa.trayecto_desde(r.x, r.y, nodo, meta, self.bloqueados, nombre)
        if nuevo:
            r.trayecto, r.s, r.nodo = nuevo, 0.0, meta

    # ------------------------------------------------------------------ paso de simulación
    def paso(self, dt_real: float) -> None:
        """Avanza la simulación `dt_real` segundos reales (máx. 0.5 s por paso)."""
        dt_real = max(0.0, min(dt_real, 0.5))
        with self.lock:
            self.rt += dt_real
            dt_sim = dt_real * self.factor
            self.reloj_sim += dt_sim
            for r in list(self.repartidores.values()):
                if r.oferta:
                    p = self.pedidos.get(r.oferta["clave"])
                    if not p or p.estado != "buscando":
                        r.oferta = None
                    else:
                        automatico = self.bots_aceptan if r.bot else r.auto_aceptar
                        if automatico and self.rt >= r.oferta["bot_en"]:
                            self._aceptar(r)
                        elif self.rt >= r.oferta["expira"]:
                            self._rechazar(r, "tiempo agotado")
                if r.trabajo:
                    fase = r.trabajo["fase"]
                    if fase == "cargando":
                        if self.rt >= r.trabajo["hasta"]:
                            self._salir_a_cliente(r)
                    elif fase == "en_puerta":
                        if (r.bot or r.auto_aceptar) and self.rt >= r.trabajo["puerta"]:
                            self._entregar(r)
                    else:
                        self._avanzar(r, VEL_UNIDADES * dt_sim)
                elif r.en_linea and not r.oferta:
                    self._avanzar(r, VEL_PASEO * dt_sim)
            for p in list(self.pedidos.values()):
                if p.estado == "buscando" and p.oferta_a is None and self.rt >= p.siguiente_intento:
                    self._despachar(p)
            generar = self.pedidos_automaticos and self.rt >= self.proximo_automatico
            if generar:
                self.proximo_automatico = self.rt + 35
            self._olvidar_terminados()
        if generar:
            self.generar_pedido()
        self.aplicar_escrituras()

    def _olvidar_terminados(self) -> None:
        terminados = [p for p in self.pedidos.values() if p.estado in ("entregado", "cancelado", "externo")]
        if len(terminados) > 40:
            terminados.sort(key=lambda p: p.entregado_sim or p.creado_sim)
            for p in terminados[:-40]:
                if p.estado != "externo":
                    del self.pedidos[p.clave]

    def aplicar_escrituras(self) -> None:
        """Guarda en PostgreSQL los cambios de etapa pendientes."""
        with self._escribir_lock:
            with self.lock:
                pendientes, self._escrituras = self._escrituras, []
            for op in pendientes:
                try:
                    if op[0] == "asignar":
                        if not self.repo.asignar(op[1], op[2], op[3]):
                            self._conflicto(op[1], op[2])
                    elif op[0] == "etapa":
                        self.repo.cambiar_etapa(op[1], op[2], op[3])
                    elif op[0] == "entregar":
                        self.repo.entregar(op[1], op[2], op[3])
                except Exception as exc:
                    self.ultimo_error = f"{type(exc).__name__}: {exc}"
                    with self.lock:
                        self._log(f"No se pudo guardar {op[0]} de {op[1]}-{op[2]}; se reintentará")
                        self._escrituras.append(op)
                    break

    def _conflicto(self, zona: str, pedido_id: int) -> None:
        """El pedido ya fue asignado por otra vía: el motor lo suelta."""
        with self.lock:
            p = self.pedidos.get((zona, pedido_id))
            if not p:
                return
            r = self._rep(p.repartidor_id)
            if r and r.trabajo and r.trabajo["clave"] == p.clave:
                r.trabajo, r.trayecto = None, None
            p.estado, p.repartidor_id = "externo", None
            self._log(f"{self._id(p)} ya estaba asignado desde administración")

    # ------------------------------------------------------------------ acciones del repartidor humano
    def conectar(self, usuario_id: int, en_linea: bool) -> Repartidor:
        with self.lock:
            r = self._exigir(usuario_id)
            if not en_linea and (r.trabajo or r.oferta):
                raise ValueError("Termina o rechaza tu pedido antes de desconectarte")
            if r.en_linea != en_linea:
                r.en_linea = en_linea
                if not en_linea:
                    r.trayecto = None
                self._log(f"{r.nombre} {'se conectó' if en_linea else 'se desconectó'}")
            return r

    def responder_oferta(self, usuario_id: int, aceptar: bool) -> bool:
        with self.lock:
            r = self._exigir(usuario_id)
            if not r.oferta:
                raise LookupError("No tienes ninguna oferta pendiente")
            ok = self._aceptar(r) if aceptar else (self._rechazar(r, "rechazado") or False)
        self.aplicar_escrituras()
        return ok

    def confirmar_entrega(self, usuario_id: int, codigo: str) -> PedidoSim:
        import hmac
        with self.lock:
            r = self._exigir(usuario_id)
            if not r.trabajo or r.trabajo["fase"] != "en_puerta":
                raise LookupError("Todavía no llegas al domicilio del cliente")
            p = self.pedidos[r.trabajo["clave"]]
            if not hmac.compare_digest(codigo.strip(), p.codigo):
                raise PermissionError("Código incorrecto. Pídelo de nuevo al cliente.")
            self._entregar(r)
        self.aplicar_escrituras()
        return p

    def auto_aceptar(self, usuario_id: int, valor: bool) -> None:
        with self.lock:
            self._exigir(usuario_id).auto_aceptar = valor

    def _exigir(self, usuario_id: int) -> Repartidor:
        r = self.repartidores.get(usuario_id)
        if r is None:
            raise LookupError("Tu cuenta aún no aparece en la simulación; intenta en unos segundos")
        return r

    # ------------------------------------------------------------------ acciones del cliente y admin
    def cancelar(self, zona: str, pedido_id: int) -> None:
        with self.lock:
            p = self.pedidos.get((zona, pedido_id))
            if not p:
                return
            r = self._rep(p.oferta_a)
            if r and r.oferta and r.oferta["clave"] == p.clave:
                r.oferta = None
            p.estado, p.oferta_a = "cancelado", None
            self._log(f"{self._id(p)} cancelado por el cliente")

    def generar_pedido(self) -> dict | None:
        libres = [n.id for n in mapa.NODOS if n.id not in mapa.NODOS_SUCURSAL]
        destino = self.rng.choice(libres)
        nodo = mapa.NODOS[destino]
        zona = mapa.zona_mas_cercana(nodo.x, nodo.y)
        try:
            creado = self.repo.crear_pedido_demo(zona, destino)
        except Exception as exc:
            with self.lock:
                self._log(f"No se pudo generar un pedido: {exc}")
            return None
        if creado is None:
            with self.lock:
                self._log("Pedido automático omitido: sin existencias")
            return None
        self.ultima_sincronizacion = -math.inf   # se incorpora en la siguiente sincronización
        return creado

    def cerrar_calle(self) -> str | None:
        with self.lock:
            candidatos = []
            for r in self.repartidores.values():
                if r.trayecto and r.trabajo and r.trabajo["fase"] in ("a_sucursal", "en_camino"):
                    _, _, _, k = r.trayecto.posicion(r.s)
                    for a, b in zip(r.trayecto.puntos[k + 1:], r.trayecto.puntos[k + 2:]):
                        if a.nodo is not None and b.nodo is not None:
                            t = next((i for v, i in mapa.vecinos(a.nodo, self.bloqueados) if v == b.nodo), None)
                            if t is not None:
                                candidatos.append(t)
            if not candidatos:
                candidatos = [k for k, t in enumerate(mapa.TRAMOS) if k not in self.bloqueados and t.clase != "anillo"]
            for _ in range(12):
                if not candidatos:
                    return None
                k = self.rng.choice(candidatos)
                self.bloqueados.add(k)
                if mapa.conectado(self.bloqueados):
                    nombre = mapa.TRAMOS[k].nombre
                    self._log(f"Obra en {nombre}: calle cerrada. Se recalculan rutas.")
                    for r in self.repartidores.values():
                        self._reencaminar(r)
                    for p in self.pedidos.values():
                        if p.estado in ACTIVOS:
                            p.largo_tramo = mapa.largo_ruta(p.sucursal, p.destino, self.bloqueados)
                    return nombre
                self.bloqueados.discard(k)
                candidatos.remove(k)
            return None

    def abrir_calles(self) -> None:
        with self.lock:
            if self.bloqueados:
                self.bloqueados.clear()
                self._log("Calles reabiertas.")

    # ------------------------------------------------------------------ lectura
    def _eta_min(self, p: PedidoSim) -> int | None:
        r = self._rep(p.repartidor_id)
        if p.estado not in ACTIVOS or p.estado == "buscando" or not r or not r.trabajo:
            return None
        restante = (r.trayecto.total - r.s) if r.trayecto else 0.0
        fase = r.trabajo["fase"]
        unidades = {"a_sucursal": restante + p.largo_tramo + 25, "cargando": p.largo_tramo + 25,
                    "en_camino": restante}.get(fase, 0.0)
        return max(0, math.ceil(unidades / (VEL_UNIDADES * 60)))

    def _ruta(self, r: Repartidor) -> list[list[float]] | None:
        if not r.trayecto:
            return None
        return [[round(x, 1), round(y, 1)] for x, y in r.trayecto.restante(r.s)]

    def _tramo_pendiente(self, p: PedidoSim) -> list[list[float]] | None:
        ids = mapa.ruta_mas_corta(p.sucursal, p.destino, self.bloqueados)
        return [[mapa.NODOS[i].x, mapa.NODOS[i].y] for i in ids] if ids else None

    def repartidor_publico(self, r: Repartidor, detalle: bool = False) -> dict:
        estado = "desconectado" if not r.en_linea else "en_entrega" if r.trabajo else \
            "con_oferta" if r.oferta else "disponible"
        datos = {"id": r.usuario_id, "nombre": r.nombre, "color": r.color, "placa": r.placa,
                 "bot": r.bot, "en_linea": r.en_linea, "estado": estado,
                 "x": round(r.x, 1), "y": round(r.y, 1), "angulo": round(r.angulo, 3),
                 "entregas": r.entregas, "ganancia": r.ganancia,
                 "pedido": "{}-{}".format(*r.trabajo["clave"]) if r.trabajo else None,
                 "fase": r.trabajo["fase"] if r.trabajo else None}
        if detalle or r.trabajo:
            datos["ruta"] = self._ruta(r)
        return datos

    def pedido_publico(self, p: PedidoSim, con_codigo: bool = False) -> dict:
        r = self._rep(p.repartidor_id)
        ofrecido = self._rep(p.oferta_a)
        datos = {
            "zona": p.zona, "id": p.pedido_id, "clave": self._id(p), "cliente": p.cliente,
            "estado": p.estado, "estado_texto": ESTADOS.get(p.estado, p.estado),
            "total": p.total, "articulos": p.articulos,
            "sucursal": {**mapa.SUCURSALES[p.zona], "x": mapa.NODOS[p.sucursal].x, "y": mapa.NODOS[p.sucursal].y},
            "destino": {"nodo": p.destino, "x": mapa.NODOS[p.destino].x, "y": mapa.NODOS[p.destino].y,
                        "etiqueta": mapa.etiqueta(p.destino)},
            "repartidor": self.repartidor_publico(r, detalle=True) if r else None,
            "ofrecido_a": ofrecido.nombre if ofrecido else None,
            "eta_min": self._eta_min(p),
            "tramo_pendiente": self._tramo_pendiente(p) if p.estado in ("a_sucursal", "cargando") else None,
            "minutos_totales": round((p.entregado_sim - p.creado_sim) / 60) if p.entregado_sim else None,
        }
        if con_codigo and p.estado in ACTIVOS and p.estado != "buscando":
            datos["codigo_entrega"] = p.codigo
        return datos

    def seguimiento(self, zona: str, pedido_id: int, con_codigo: bool) -> dict | None:
        with self.lock:
            p = self.pedidos.get((zona, pedido_id))
            return self.pedido_publico(p, con_codigo) if p and p.estado != "externo" else None

    def flota(self) -> dict:
        with self.lock:
            entregados = [p for p in self.pedidos.values() if p.estado == "entregado" and p.entregado_sim]
            promedio = round(sum(p.entregado_sim - p.creado_sim for p in entregados) / len(entregados) / 60) \
                if entregados else None
            activos = [p for p in self.pedidos.values() if p.estado in ACTIVOS]
            visibles = sorted((p for p in self.pedidos.values() if p.estado != "externo"),
                              key=lambda p: p.creado_sim, reverse=True)[:15]
            return {
                "hora": self.hora(), "factor": self.factor, "bots_aceptan": self.bots_aceptan,
                "pedidos_automaticos": self.pedidos_automaticos,
                "cerrados": sorted(self.bloqueados),
                "indicadores": {
                    "pedidos_activos": len(activos), "entregados": len(entregados),
                    "en_linea": sum(r.en_linea for r in self.repartidores.values()),
                    "repartidores": len(self.repartidores), "tiempo_promedio_min": promedio,
                    "ventas": round(sum(p.total for p in self.pedidos.values() if p.estado != "cancelado"), 2),
                },
                "repartidores": [self.repartidor_publico(r) for r in self.repartidores.values()],
                "pedidos": [self.pedido_publico(p) for p in visibles],
                "bitacora": list(self.bitacora)[:20],
                "error": self.ultimo_error,
                "simulation": True,
            }

    def estado_repartidor(self, usuario_id: int) -> dict:
        with self.lock:
            r = self._exigir(usuario_id)
            datos = self.repartidor_publico(r, detalle=True)
            datos["auto_aceptar"] = r.auto_aceptar
            datos["oferta"] = None
            datos["trabajo"] = None
            if r.oferta:
                p = self.pedidos[r.oferta["clave"]]
                datos["oferta"] = {
                    "pedido": self.pedido_publico(p),
                    "segundos": max(0, math.ceil(r.oferta["expira"] - self.rt)),
                    "a_sucursal": mapa.formato_distancia(r.oferta["a_sucursal"]),
                    "con_carga": mapa.formato_distancia(p.largo_tramo),
                    "ganancia": p.pago_repartidor,
                    "vista_previa": [[round(x, 1), round(y, 1)] for x, y in r.oferta["vista_previa"]],
                }
            if r.trabajo:
                p = self.pedidos[r.trabajo["clave"]]
                trabajo = {"fase": r.trabajo["fase"], "pedido": self.pedido_publico(p),
                           "ganancia": p.pago_repartidor, "navegacion": None, "pasos": []}
                if r.trayecto and r.trabajo["fase"] in ("a_sucursal", "en_camino"):
                    lista = mapa.pasos(r.trayecto)
                    i = 0
                    while i < len(lista) - 1 and r.s >= lista[i]["fin"] - 0.001:
                        i += 1
                    siguiente = lista[min(i + 1, len(lista) - 1)]
                    icono, texto = mapa.texto_giro(siguiente["giro"], siguiente["calle"])
                    trabajo["navegacion"] = {
                        "icono": icono, "texto": texto,
                        "distancia": "Has llegado" if i >= len(lista) - 1
                        else "en " + mapa.formato_distancia(max(0.0, lista[i]["fin"] - r.s))}
                    trabajo["pasos"] = [
                        {"texto": mapa.texto_giro(s["giro"], s["calle"])[1],
                         "distancia": mapa.formato_distancia(s["fin"] - s["inicio"])}
                        for s in lista[i:i + 5]]
                datos["trabajo"] = trabajo
            return datos


class Hilo:
    """Ejecuta el motor en segundo plano: paso cada 0.2 s y sincroniza cada 2 s."""

    def __init__(self, motor: Motor, intervalo: float = 0.2, sincronizar_cada: float = 2.0) -> None:
        self.motor, self.intervalo, self.sincronizar_cada = motor, intervalo, sincronizar_cada
        self._detener = threading.Event()
        self._hilo = threading.Thread(target=self._ciclo, name="simulador-entregas", daemon=True)

    def iniciar(self) -> None:
        self._hilo.start()

    def detener(self) -> None:
        self._detener.set()
        self._hilo.join(timeout=5)

    def _ciclo(self) -> None:
        anterior = time.monotonic()
        while not self._detener.is_set():
            ahora = time.monotonic()
            if ahora - self.motor.ultima_sincronizacion >= self.sincronizar_cada:
                self.motor.ultima_sincronizacion = ahora
                self.motor.sincronizar()
            self.motor.paso(ahora - anterior)
            anterior = ahora
            self._detener.wait(self.intervalo)

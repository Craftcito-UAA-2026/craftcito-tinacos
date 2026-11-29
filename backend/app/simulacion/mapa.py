"""Mapa esquemático de Aguascalientes: red de calles, rutas e indicaciones.

Es una cuadrícula ilustrativa de 7×7 cruces con nombres de vialidades reales;
las distancias no son exactas. Una unidad del mapa equivale a ~12 m.
"""
from __future__ import annotations

import heapq
import math
from dataclasses import dataclass, field

METROS_POR_UNIDAD = 12
XS = (90, 220, 350, 500, 640, 780, 910)
YS = (70, 180, 290, 360, 450, 560, 650)
CALLES_H = ("Tercer Anillo Norte", "Av. Convención de 1914", "Av. López Mateos",
            "Av. Madero", "Calle Nieto", "Av. Las Américas", "Tercer Anillo Sur")
CALLES_V = ("Tercer Anillo Poniente", "Av. Héroe de Nacozari", "Av. Independencia",
            "Calle Zaragoza", "Av. Aguascalientes", "Av. Universidad", "Tercer Anillo Oriente")
_FALTAN_H = {(1, 2), (4, 4)}   # tramos horizontales (i, j) que no existen
_FALTAN_V = {(2, 3), (5, 4)}   # tramos verticales (i, j) que no existen


def nid(i: int, j: int) -> int:
    return i * 7 + j


@dataclass(frozen=True)
class Nodo:
    id: int
    x: float
    y: float
    i: int
    j: int


@dataclass
class Tramo:
    a: int
    b: int
    nombre: str
    clase: str  # anillo | avenida | calle
    largo: float


NODOS: list[Nodo] = [Nodo(nid(i, j), XS[i], YS[j], i, j) for i in range(7) for j in range(7)]
TRAMOS: list[Tramo] = []
_VECINOS: dict[int, list[tuple[int, int]]] = {n.id: [] for n in NODOS}  # nodo -> [(vecino, índice tramo)]


def _agregar(a: int, b: int, nombre: str, clase: str) -> None:
    na, nb = NODOS[a], NODOS[b]
    TRAMOS.append(Tramo(a, b, nombre, clase, math.hypot(na.x - nb.x, na.y - nb.y)))
    k = len(TRAMOS) - 1
    _VECINOS[a].append((b, k))
    _VECINOS[b].append((a, k))


for _j in range(7):
    for _i in range(6):
        if (_i, _j) not in _FALTAN_H:
            _agregar(nid(_i, _j), nid(_i + 1, _j), CALLES_H[_j],
                     "anillo" if _j in (0, 6) else "calle" if _j == 4 else "avenida")
for _i in range(7):
    for _j in range(6):
        if (_i, _j) not in _FALTAN_V:
            _agregar(nid(_i, _j), nid(_i, _j + 1), CALLES_V[_i],
                     "anillo" if _i in (0, 6) else "calle" if _i == 3 else "avenida")
_agregar(nid(1, 5), nid(2, 4), "Calzada Diagonal", "avenida")
_agregar(nid(2, 4), nid(3, 3), "Calzada Diagonal", "avenida")
_agregar(nid(5, 2), nid(4, 3), "Av. Universidad (diagonal)", "avenida")

# Sucursales reales del sistema (una por zona/fragmento) ubicadas en el mapa.
SUCURSALES = {
    "norte": {"nombre": "Sucursal Norte", "clave": "N", "nodo": nid(4, 1)},
    "centro": {"nombre": "Sucursal Centro", "clave": "C", "nodo": nid(3, 4)},
    "sur": {"nombre": "Sucursal Sur", "clave": "S", "nodo": nid(2, 5)},
}
NODOS_SUCURSAL = {s["nodo"] for s in SUCURSALES.values()}
COLONIAS = [
    {"nombre": "Centro", "nodo": nid(3, 3)},
    {"nombre": "Las Américas", "nodo": nid(5, 5)},
    {"nombre": "Bosques del Prado", "nodo": nid(1, 2)},
    {"nombre": "Ojocaliente", "nodo": nid(5, 3)},
    {"nombre": "Jardines de la Concepción", "nodo": nid(1, 5)},
]
REFERENCIAS = [
    {"nombre": "Jardín de San Marcos", "x": 425, "y": 330},
    {"nombre": "Parque Rodolfo Landeros", "x": 425, "y": 510},
    {"nombre": "Expoplaza", "x": 710, "y": 612},
    {"nombre": "Plaza de la Patria", "x": 500, "y": 392},
    {"nombre": "UAA", "x": 780, "y": 164},
    {"nombre": "Estadio Victoria", "x": 780, "y": 486},
    {"nombre": "Río San Pedro", "x": 225, "y": 520},
]
PARQUES = [(362, 462, 126, 88), (362, 302, 126, 50), (652, 572, 116, 68)]
RIO = "M150 20 C185 190 285 290 262 430 S150 600 196 700"


def zona_mas_cercana(x: float, y: float) -> str:
    return min(SUCURSALES, key=lambda z: math.hypot(
        NODOS[SUCURSALES[z]["nodo"]].x - x, NODOS[SUCURSALES[z]["nodo"]].y - y))


def etiqueta(nodo: int) -> str:
    n = NODOS[nodo]
    base = f"{CALLES_V[n.i]} y {CALLES_H[n.j]}"
    colonia = next((c["nombre"] for c in COLONIAS if c["nodo"] == nodo), None)
    return f"{colonia} · {base}" if colonia else base


def tramo_entre(a: int, b: int) -> Tramo | None:
    return next((TRAMOS[k] for v, k in _VECINOS[a] if v == b), None)


def vecinos(nodo: int, bloqueados: set[int]) -> list[tuple[int, int]]:
    return [(v, k) for v, k in _VECINOS[nodo] if k not in bloqueados]


def ruta_mas_corta(desde: int, hasta: int, bloqueados: set[int] | frozenset = frozenset()) -> list[int] | None:
    """Dijkstra sobre la red; devuelve la lista de nodos o None si no hay camino."""
    if desde == hasta:
        return [desde]
    dist = {desde: 0.0}
    previo: dict[int, int] = {}
    cola = [(0.0, desde)]
    while cola:
        d, u = heapq.heappop(cola)
        if u == hasta:
            break
        if d > dist.get(u, math.inf):
            continue
        for v, k in _VECINOS[u]:
            if k in bloqueados:
                continue
            nd = d + TRAMOS[k].largo
            if nd < dist.get(v, math.inf):
                dist[v], previo[v] = nd, u
                heapq.heappush(cola, (nd, v))
    if hasta not in previo:
        return None
    camino = [hasta]
    while camino[-1] != desde:
        camino.append(previo[camino[-1]])
    return camino[::-1]


def conectado(bloqueados: set[int]) -> bool:
    vistos, pila = {0}, [0]
    while pila:
        u = pila.pop()
        for v, _ in vecinos(u, bloqueados):
            if v not in vistos:
                vistos.add(v)
                pila.append(v)
    return len(vistos) == len(NODOS)


@dataclass
class Punto:
    x: float
    y: float
    nodo: int | None = None


@dataclass
class Trayecto:
    """Polilínea recorrible: puntos, distancia acumulada y nombre de cada tramo."""
    puntos: list[Punto]
    nombres: list[str]
    acumulado: list[float] = field(default_factory=list)

    def __post_init__(self) -> None:
        self.acumulado = [0.0]
        for a, b in zip(self.puntos, self.puntos[1:]):
            self.acumulado.append(self.acumulado[-1] + math.hypot(b.x - a.x, b.y - a.y))

    @property
    def total(self) -> float:
        return self.acumulado[-1]

    def posicion(self, s: float) -> tuple[float, float, float, int]:
        """(x, y, ángulo, índice de tramo) a la distancia s del inicio."""
        s = max(0.0, min(s, self.total))
        k = 0
        while k < len(self.puntos) - 2 and self.acumulado[k + 1] < s:
            k += 1
        a = self.puntos[k]
        if len(self.puntos) == 1:
            return a.x, a.y, 0.0, 0
        b = self.puntos[k + 1]
        largo = (self.acumulado[k + 1] - self.acumulado[k]) or 1.0
        t = (s - self.acumulado[k]) / largo
        return a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, math.atan2(b.y - a.y, b.x - a.x), k

    def restante(self, s: float) -> list[tuple[float, float]]:
        x, y, _, k = self.posicion(s)
        return [(x, y)] + [(p.x, p.y) for p in self.puntos[k + 1:]]


def trayecto_desde(x: float, y: float, inicio: int, destino: int,
                   bloqueados: set[int], primer_nombre: str | None = None) -> Trayecto | None:
    """Ruta desde una posición libre pasando por el nodo `inicio` hasta `destino`."""
    ids = ruta_mas_corta(inicio, destino, bloqueados)
    if ids is None:
        return None
    n0 = NODOS[inicio]
    puntos, nombres = [Punto(x, y)], []
    if math.hypot(n0.x - x, n0.y - y) > 0.5:
        puntos.append(Punto(n0.x, n0.y, inicio))
        nombres.append(primer_nombre or "Calle local")
    else:
        puntos[0].nodo = inicio
    for a, b in zip(ids, ids[1:]):
        puntos.append(Punto(NODOS[b].x, NODOS[b].y, b))
        nombres.append(tramo_entre(a, b).nombre)
    return Trayecto(puntos, nombres)


def largo_ruta(desde: int, hasta: int, bloqueados: set[int]) -> float:
    ids = ruta_mas_corta(desde, hasta, bloqueados)
    if not ids:
        return 0.0
    return sum(tramo_entre(a, b).largo for a, b in zip(ids, ids[1:]))


GIROS = {
    "inicio": ("↑", "Sal por {}"), "recto": ("↑", "Continúa por {}"),
    "derecha": ("↱", "Gira a la derecha en {}"), "izquierda": ("↰", "Gira a la izquierda en {}"),
    "llegada": ("●", "Llegas a tu destino"),
}


def pasos(t: Trayecto) -> list[dict]:
    """Indicaciones de navegación agrupando tramos consecutivos de la misma calle."""
    n = len(t.puntos) - 1
    if n < 1:
        return [{"calle": "", "inicio": 0.0, "fin": 0.0, "giro": "llegada"}]

    def vec(i: int) -> tuple[float, float]:
        return t.puntos[i + 1].x - t.puntos[i].x, t.puntos[i + 1].y - t.puntos[i].y

    resultado, i, previo = [], 0, None
    while i < n:
        j = i
        while j + 1 < n and t.nombres[j + 1] == t.nombres[i]:
            j += 1
        vx, vy = vec(i)
        giro = "inicio"
        if previo:
            cruz = previo[0] * vy - previo[1] * vx
            punto = previo[0] * vx + previo[1] * vy
            angulo = math.degrees(math.atan2(cruz, punto))
            giro = "recto" if abs(angulo) < 25 else "derecha" if angulo > 0 else "izquierda"
        resultado.append({"calle": t.nombres[i], "inicio": t.acumulado[i], "fin": t.acumulado[j + 1], "giro": giro})
        previo = vec(j)
        i = j + 1
    resultado.append({"calle": "", "inicio": t.total, "fin": t.total, "giro": "llegada"})
    return resultado


def texto_giro(giro: str, calle: str) -> tuple[str, str]:
    icono, plantilla = GIROS[giro]
    return icono, plantilla.format(calle)


def formato_distancia(unidades: float) -> str:
    metros = unidades * METROS_POR_UNIDAD
    if metros < 950:
        return f"{max(10, round(metros / 10) * 10)} m"
    return f"{metros / 1000:.1f} km"


def datos_mapa(bloqueados: set[int]) -> dict:
    """Todo lo que el cliente necesita para dibujar el mapa."""
    return {
        "ancho": 1000, "alto": 720, "metros_por_unidad": METROS_POR_UNIDAD,
        "nodos": [{"id": n.id, "x": n.x, "y": n.y} for n in NODOS],
        "tramos": [{"id": k, "a": t.a, "b": t.b, "nombre": t.nombre, "clase": t.clase,
                    "cerrado": k in bloqueados} for k, t in enumerate(TRAMOS)],
        "calles_h": [{"nombre": nombre, "y": YS[j]} for j, nombre in enumerate(CALLES_H)],
        "calles_v": [{"nombre": nombre, "x": XS[i]} for i, nombre in enumerate(CALLES_V)],
        "sucursales": [{"zona": z, **s, "x": NODOS[s["nodo"]].x, "y": NODOS[s["nodo"]].y}
                       for z, s in SUCURSALES.items()],
        "colonias": [{**c, "etiqueta": etiqueta(c["nodo"])} for c in COLONIAS],
        "referencias": REFERENCIAS,
        "parques": [{"x": x, "y": y, "w": w, "h": h} for x, y, w, h in PARQUES],
        "rio": RIO,
        "simulation": True,
    }

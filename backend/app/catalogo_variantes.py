"""Variantes comerciales del catálogo de demostración (952 SKU nuevos → 1,000 en total).

Se generan de forma DETERMINISTA a partir de familias reales del ramo hidráulico:
capacidades, diámetros, materiales, potencias, presentaciones y tipos de conexión.
Reglas:
- Cada SKU es estable y descriptivo (familia-atributos), p. ej. ``CON-CD90-CU-34``.
- No hay nombres genéricos ni duplicados con nombres "casi iguales": cada variante difiere
  en al menos un atributo técnico (medida, material, potencia, capacidad o presentación) y
  se excluyen las combinaciones que ya existen en los 48 productos curados.
- Precios de REFERENCIA en MXN calculados con fórmulas por familia (crecen con la medida,
  la potencia o la capacidad). No son cotizaciones de fabricantes.
- Marcas ficticias. No se mencionan certificaciones oficiales.
- Existencias por zona reproducibles (hash del SKU y la zona): agotados, pocas unidades,
  disponibilidad normal y abundante, distintas en norte, centro y sur.

Este módulo no importa ``catalogo_demo`` (evita la importación circular): recibe la clase
del producto y los productos curados como parámetros.
"""
from __future__ import annotations

import hashlib
import math
import re
import unicodedata
from decimal import Decimal
from fractions import Fraction
from itertools import product as combinar

# Diámetros nominales: (texto, código para el SKU, pulgadas).
D = {t: (t, c, v) for t, c, v in [
    ("1/4", "14", 0.25), ("3/8", "38", 0.375), ("1/2", "12", 0.5), ("3/4", "34", 0.75),
    ("1", "1", 1.0), ("1-1/4", "114", 1.25), ("1-1/2", "112", 1.5), ("2", "2", 2.0),
    ("2-1/2", "212", 2.5), ("3", "3", 3.0), ("4", "4", 4.0), ("6", "6", 6.0)]}
ORDEN_D = list(D)

HP = {0.25: "1/4", 0.33: "1/3", 0.5: "1/2", 0.75: "3/4", 1.0: "1", 1.5: "1-1/2", 2.0: "2", 3.0: "3"}

PVC, CPVC, COBRE, GALV, PPR, NEGRO, LATON = "#F4F7F7", "#EBDDBA", "#C87533", "#B8C2C6", "#6BAF5A", "#2E3437", "#C9A04A"

# Cantidades objetivo por categoría (1,000 en total, incluidos los 48 curados).
OBJETIVO = {
    "Tinacos": 70, "Cisternas": 50, "Bombas de agua": 80, "Presurizadores": 50,
    "Tuberías PVC y CPVC": 150, "Conexiones hidráulicas": 220, "Válvulas y llaves de paso": 150,
    "Filtros de agua": 80, "Accesorios hidráulicos": 100, "Kits de instalación": 50,
}


def precio(valor: float) -> Decimal:
    """Precio de referencia redondeado comercialmente (termina en 9; mínimo $19)."""
    return Decimal(f"{max(19, round(valor / 10) * 10 - 1)}.00")


def existencias(sku: str) -> tuple[int, int, int]:
    """Existencias por zona reproducibles: ~8 % agotado, ~22 % pocas, ~45 % normal, ~25 % abundante."""
    valores = []
    for zona in ("norte", "centro", "sur"):
        h = int.from_bytes(hashlib.sha256(f"{sku}:{zona}".encode()).digest()[:8], "big")
        tramo, resto = h % 100, (h // 100) % 1000
        if tramo < 8:
            valores.append(0)
        elif tramo < 30:
            valores.append(1 + resto % 5)
        elif tramo < 75:
            valores.append(6 + resto % 15)
        else:
            valores.append(21 + resto % 60)
    return tuple(valores)


def _miles(n: int) -> str:
    return f"{n:,}"


def _dim_tanque(litros: int, relacion: float = 1.25) -> tuple[str, str]:
    """Altura y diámetro aproximados de un tanque vertical (V = π r² h, h = relación·d)."""
    v = litros / 1000
    d = (4 * v / (math.pi * relacion)) ** (1 / 3)
    return f"{d * relacion:.2f} m", f"{d:.2f} m"


APLICACION = {
    "Tinacos": "Almacenamiento de agua potable", "Cisternas": "Reserva de agua",
    "Bombas de agua": "Bombeo de agua limpia", "Presurizadores": "Presión constante en la red",
    "Tuberías PVC y CPVC": "Conducción de agua", "Conexiones hidráulicas": "Instalaciones residenciales",
    "Válvulas y llaves de paso": "Control y cierre de agua", "Filtros de agua": "Tratamiento de agua",
    "Accesorios hidráulicos": "Instalación y mantenimiento", "Kits de instalación": "Instalación completa",
}
COMPLEMENTO = {
    "Accesorios hidráulicos": "Accesorio para instalación y mantenimiento hidráulico residencial.",
    "Kits de instalación": "Incluye instructivo de armado.",
}


class _Fabrica:
    def __init__(self, clase, base) -> None:
        self.clase = clase
        self.skus = {p.sku for p in base}
        self.nombres = {p.nombre.lower() for p in base}

    def __call__(self, sku, nombre, categoria, marca, valor, descripcion, specs, figura, args, rotulo):
        # SKU solo con A-Z, 0-9 y guiones (sin acentos): la imagen debe cumplir el CHECK de la BD.
        sku = unicodedata.normalize("NFKD", sku).encode("ascii", "ignore").decode().upper()
        if not re.fullmatch(r"[A-Z]{3}(-[A-Z0-9]+)+", sku):
            raise ValueError(f"SKU inválido: {sku}")
        if sku in self.skus or nombre.lower() in self.nombres:
            return None   # ya existe entre los curados: no se duplica
        self.skus.add(sku)
        self.nombres.add(nombre.lower())
        if len(specs) < 3:
            specs = {**specs, "Aplicación": APLICACION[categoria]}
        if len(descripcion) < 60:
            descripcion = f"{descripcion} {COMPLEMENTO.get(categoria, 'Precio de referencia de demostración.')}"
        return self.clase(sku, nombre, categoria, marca, precio(valor), descripcion, specs,
                          existencias(sku), figura=figura, figura_args=tuple(args), rotulo=rotulo)


def _repartir(familias: list[list], n: int) -> list:
    """Toma n productos alternando entre familias (todas quedan representadas)."""
    familias = [[p for p in f if p is not None] for f in familias]
    elegidos, i = [], 0
    while len(elegidos) < n:
        if not any(familias):
            raise ValueError(f"Faltan variantes: {len(elegidos)} de {n}")
        f = familias[i % len(familias)]
        if f:
            elegidos.append(f.pop(0))
        i += 1
    return elegidos


# --------------------------------------------------------------------------- tinacos
def _tinacos(f):
    cat = "Tinacos"
    bicapa, tricapa, industrial, termico, bajo = [], [], [], [], []
    for cap, (color, cc, tono) in combinar([250, 300, 450, 600, 750, 1100, 1500, 1700, 2000, 2500, 3000],
                                            [("negro", "NG", "#1F2A2E"), ("arena", "AR", "#B89B74"),
                                             ("gris", "GR", "#5A6B70")]):
        if color == "negro" and cap in (450, 600, 750, 1100):
            continue
        alto, diam = _dim_tanque(cap)
        bicapa.append(f(f"TIN-BIC-{cap:05d}-{cc}", f"Tinaco bicapa {_miles(cap)} L color {color}", cat, "AquaRoca",
                        (400 + 2.3 * cap) * (1.0 if color == "negro" else 1.03),
                        f"Tinaco de polietileno bicapa de {_miles(cap)} litros en color {color}, con capa interior "
                        "blanca antibacterial y protección UV para instalar en azotea.",
                        {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno bicapa", "Color": color.capitalize(),
                         "Altura": alto, "Diámetro": diam, "Incluye": "Tapa roscada"},
                        "tinaco", (f"{_miles(cap)} L", tono, 95 + min(cap, 5000) ** 0.5 * 1.55,
                                   min(95 + min(cap, 5000) ** 0.5 * 1.6, 230), False), f"{_miles(cap)} L {color}"))
    for cap, equipado in combinar([600, 750, 1100, 1200, 1500, 2000, 2500, 3000, 5000], [False, True]):
        if (cap, equipado) in ((1200, True), (2500, False)):
            continue   # TIN-1200 y TIN-2500 ya existen
        alto, diam = _dim_tanque(cap)
        nombre = f"Tinaco tricapa {_miles(cap)} L" + (" equipado" if equipado else "")
        tricapa.append(f(f"TIN-TRI-{cap:05d}-{'EQ' if equipado else 'ST'}", nombre, cat, "Fluvia",
                         (400 + 2.3 * cap) * 1.15 + (650 if equipado else 0),
                         f"Tinaco tricapa de {_miles(cap)} litros con capa intermedia de espuma que conserva el agua "
                         "más fresca." + (" Incluye válvula de llenado, filtro de entrada y multiconector." if equipado
                                         else " Se entrega con tapa roscada."),
                         {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno tricapa", "Altura": alto,
                          "Diámetro": diam,
                          "Incluye": "Válvula de llenado, filtro y multiconector" if equipado else "Tapa roscada"},
                         "tinaco", (f"{_miles(cap)} L", "#3C6E8F", 95 + min(cap, 5000) ** 0.5 * 1.55,
                                    min(95 + min(cap, 5000) ** 0.5 * 1.6, 230), equipado),
                         f"{_miles(cap)} L {'equipado' if equipado else 'tricapa'}"))
    for cap in [7500, 10000, 15000, 20000, 25000]:
        alto, diam = _dim_tanque(cap, 1.1)
        industrial.append(f(f"TIN-IND-{cap:05d}", f"Tanque vertical industrial {_miles(cap)} L", cat, "Fluvia",
                            2.55 * cap,
                            f"Tanque vertical rotomoldeado de {_miles(cap)} litros para comercios, escuelas, "
                            "granjas o reserva de agua. Se instala sobre plancha de concreto nivelada.",
                            {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno rotomoldeado", "Altura": alto,
                             "Diámetro": diam, "Uso": "Comercial y agrícola"},
                            "tinaco", (f"{_miles(cap)} L", "#5A6B70", 165, 230, False), f"{_miles(cap)} L industrial"))
    for cap in [450, 750, 1100, 1500, 2500]:
        alto, diam = _dim_tanque(cap)
        termico.append(f(f"TIN-TER-{cap:05d}", f"Tinaco con aislante térmico {_miles(cap)} L", cat, "AquaRoca",
                         (400 + 2.3 * cap) * 1.32,
                         f"Tinaco de {_miles(cap)} litros con pared de espuma aislante que reduce el calentamiento "
                         "del agua en climas cálidos.",
                         {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno con espuma aislante",
                          "Altura": alto, "Diámetro": diam, "Incluye": "Tapa roscada"},
                         "tinaco", (f"{_miles(cap)} L", "#E4E7E2", 95 + cap ** 0.5 * 1.55,
                                    min(95 + cap ** 0.5 * 1.6, 230), False), f"{_miles(cap)} L térmico"))
    for cap in [400, 500, 600, 800, 1000, 1200, 1400, 1600]:
        alto, diam = _dim_tanque(cap, 0.7)
        bajo.append(f(f"TIN-BP-{cap:05d}", f"Tinaco de bajo perfil {_miles(cap)} L", cat, "CaudalSur",
                      (400 + 2.3 * cap) * 1.1,
                      f"Tinaco de {_miles(cap)} litros de poca altura para azoteas con restricción de altura o "
                      "bajo techumbre. Base ancha que reparte el peso.",
                      {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno bicapa", "Altura": alto,
                       "Diámetro": diam, "Incluye": "Tapa roscada"},
                      "tinaco", (f"{_miles(cap)} L", "#2B3A3F", 70 + cap ** 0.5 * 0.9,
                                 min(120 + cap ** 0.5 * 2.2, 240), False), f"{_miles(cap)} L bajo perfil"))
    return [bicapa, tricapa, industrial, termico, bajo]


# ------------------------------------------------------------------------- cisternas
def _cisternas(f):
    cat = "Cisternas"
    enterrables, horizontales, modulares, pluviales, incendio, bajas = [], [], [], [], [], []
    for cap, equipada in combinar([1100, 1200, 1700, 2200, 2800, 3500, 5000, 7500, 10000], [False, True]):
        if (cap, equipada) in ((1200, False), (2800, True), (5000, False)):
            continue   # CIS-1200, CIS-2800 y CIS-5000 ya existen
        nombre = f"Cisterna enterrable {_miles(cap)} L" + (" equipada" if equipada else "")
        alto, _ = _dim_tanque(cap, 0.9)
        enterrables.append(f(f"CIS-ENT-{cap:05d}-{'EQ' if equipada else 'ST'}", nombre, cat, "AquaRoca",
                             1500 + 3.0 * cap + (1700 if equipada else 0),
                             f"Cisterna de polietileno de {_miles(cap)} litros con nervaduras que resisten la presión del "
                             "terreno." + (" Incluye flotador, válvula de llenado, filtro y pichancha." if equipada
                                           else " Lista para enterrar sobre base compactada."),
                             {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno de alta densidad",
                              "Altura": alto, "Instalación": "Enterrada",
                              "Incluye": "Flotador, filtro y pichancha" if equipada else "Tapa de 18 pulg"},
                             "cisterna", (f"{_miles(cap)} L", 90 + cap ** 0.5 * 1.1, min(60 + cap ** 0.5 * 0.5, 105),
                                          False), f"{_miles(cap)} L {'equipada' if equipada else 'enterrable'}"))
    for cap in [3000, 5000, 7500, 15000, 20000]:
        horizontales.append(f(f"CIS-HOR-{cap:05d}", f"Cisterna horizontal {_miles(cap)} L", cat, "Fluvia", 3.1 * cap + 900,
                              f"Cisterna horizontal de {_miles(cap)} litros para reserva de agua, riego o uso industrial "
                              "ligero. Registros de acceso para mantenimiento.",
                              {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno rotomoldeado",
                               "Largo": f"{1.6 + cap / 5000:.2f} m", "Instalación": "Superficial o enterrada"},
                              "cisterna", (f"{_miles(cap)} L", 250, 80, True), f"{_miles(cap)} L horizontal"))
    for cap in [1000, 2000, 3000, 4000, 5000]:
        modulares.append(f(f"CIS-MOD-{cap:05d}", f"Cisterna modular apilable {_miles(cap)} L", cat, "CaudalSur",
                           1800 + 3.3 * cap,
                           f"Sistema de cisterna en módulos de 1,000 L que se unen para sumar {_miles(cap)} litros. "
                           "Facilita el acceso a espacios reducidos.",
                           {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno de alta densidad",
                            "Módulos": str(cap // 1000), "Instalación": "Enterrada o superficial"},
                           "cisterna", (f"{_miles(cap)} L", 120 + cap / 30, 70, True), f"{cap // 1000} módulos"))
    for cap, filtro in combinar([1000, 1500, 2500, 5000, 10000], [False, True]):
        nombre = f"Tanque de captación pluvial {_miles(cap)} L" + (" con filtro" if filtro else "")
        pluviales.append(f(f"CIS-PLU-{cap:05d}-{'FI' if filtro else 'ST'}", nombre, cat, "Fluvia",
                           1.2 * (1500 + 3.0 * cap) + (900 if filtro else 0),
                           f"Tanque de {_miles(cap)} litros para almacenar agua de lluvia del techo." +
                           (" Incluye filtro de hojas y separador de primeras lluvias." if filtro
                            else " Entrada para bajante de 4 pulg."),
                           {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno de alta densidad",
                            "Entrada": "4 pulg", "Incluye": "Filtro de hojas" if filtro else "Tapa y rebosadero"},
                           "cisterna", (f"{_miles(cap)} L", 100 + cap ** 0.5, min(60 + cap ** 0.5 * 0.45, 105), False),
                           f"{_miles(cap)} L pluvial"))
    for cap in [10000, 15000, 20000, 25000, 30000, 40000]:
        incendio.append(f(f"CIS-INC-{cap:05d}", f"Cisterna de reserva contra incendio {_miles(cap)} L", cat, "Fluvia",
                          3.2 * cap,
                          f"Cisterna de {_miles(cap)} litros con salida dedicada para sistema contra incendio y "
                          "salida independiente para consumo. Uso demostrativo.",
                          {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno rotomoldeado",
                           "Salidas": "2 independientes", "Instalación": "Enterrada"},
                          "cisterna", (f"{_miles(cap)} L", 250, 95, True), f"{_miles(cap)} L reserva"))
    for cap in [1000, 1500, 2000, 2500, 3000]:
        bajas.append(f(f"CIS-RBP-{cap:05d}", f"Cisterna rectangular de bajo perfil {_miles(cap)} L", cat, "CaudalSur",
                       (1500 + 3.0 * cap) * 1.15,
                       f"Cisterna rectangular de {_miles(cap)} litros y poca profundidad para terrenos rocosos "
                       "o con nivel freático alto.",
                       {"Capacidad": f"{_miles(cap)} L", "Material": "Polietileno de alta densidad",
                        "Altura": "0.90 m", "Instalación": "Semienterrada"},
                       "cisterna", (f"{_miles(cap)} L", 160 + cap / 25, 62, True), f"{_miles(cap)} L bajo perfil"))
    return [enterrables, horizontales, modulares, pluviales, incendio, bajas]


# ---------------------------------------------------------------------------- bombas
def _bombas(f):
    cat = "Bombas de agua"
    fam = {k: [] for k in ("per", "cen", "sum", "pozo", "auto", "rec", "sol", "fue", "multi", "dia")}

    def hp_txt(hp):
        return f"{HP[hp]} HP"

    for hp, impulsor in combinar([0.25, 0.5, 0.75, 1.0], ["latón", "acero inoxidable"]):
        if impulsor == "latón" and hp in (0.5, 0.75):
            continue   # BOM-05 y BOM-075P ya existen
        cod = "LT" if impulsor == "latón" else "IX"
        fam["per"].append(f(f"BOM-PER-{HP[hp].replace('/', '')}-{cod}",
                            f"Bomba periférica {hp_txt(hp)} impulsor de {impulsor}", cat, "HidroBrío",
                            (900 + 1400 * hp ** 0.8) * (1.25 if cod == "IX" else 1),
                            f"Bomba periférica de {hp_txt(hp)} para subir agua de la cisterna al tinaco. Impulsor de "
                            f"{impulsor} y motor con protección térmica.",
                            {"Potencia": hp_txt(hp), "Tipo": "Periférica", "Voltaje": "127 V",
                             "Material": f"Cuerpo de hierro, impulsor de {impulsor}", "Succión": "1 pulg",
                             "Altura máxima": f"{int(25 + 25 * hp)} m"},
                            "bomba", ("periferica_grande" if hp >= 0.75 else "periferica", hp_txt(hp)),
                            f"{hp_txt(hp)} periférica"))
    for hp, volt, impulsor in combinar([0.5, 0.75, 1.0, 1.5, 2.0, 3.0], ["127 V", "220 V"], ["hierro", "noryl"]):
        if hp > 1.0 and volt == "127 V":
            continue
        if hp == 1.0 and volt == "127 V" and impulsor == "hierro":
            continue   # BOM-1C ya existe
        fam["cen"].append(f(f"BOM-CEN-{HP[hp].replace('/', '').replace('-', '')}-{volt[:3]}-{impulsor[:2].upper()}",
                            f"Bomba centrífuga {hp_txt(hp)} {volt} impulsor de {impulsor}", cat, "HidroBrío",
                            (1200 + 1700 * hp ** 0.85) * (1.0 if impulsor == "hierro" else 0.92),
                            f"Bomba centrífuga de {hp_txt(hp)} para alto caudal: riego, llenado de cisternas y "
                            f"edificios de varios niveles. Alimentación {volt}.",
                            {"Potencia": hp_txt(hp), "Tipo": "Centrífuga", "Voltaje": volt,
                             "Material": f"Cuerpo de hierro, impulsor de {impulsor}",
                             "Caudal máximo": f"{int(60 + 90 * hp)} L/min", "Succión": "1-1/4 pulg"},
                            "bomba", ("centrifuga", hp_txt(hp)), f"{hp_txt(hp)} {volt}"))
    for hp, flot in combinar([0.25, 0.33, 0.5, 0.75, 1.0], [True, False]):
        if hp == 0.5 and not flot:
            continue
        fam["sum"].append(f(f"BOM-SUM-{HP[hp].replace('/', '')}-{'FL' if flot else 'SF'}",
                            f"Bomba sumergible de achique {hp_txt(hp)}" + (" con flotador" if flot else " sin flotador"),
                            cat, "HidroBrío", 1100 + 1800 * hp + (250 if flot else 0),
                            f"Bomba sumergible de {hp_txt(hp)} para vaciar cisternas, sótanos o fosas de agua limpia."
                            + (" El flotador la enciende y apaga sola." if flot else " Arranque manual."),
                            {"Potencia": hp_txt(hp), "Tipo": "Sumergible", "Voltaje": "127 V",
                             "Material": "Termoplástico y acero inoxidable", "Descarga": "1-1/4 pulg",
                             "Flotador": "Sí" if flot else "No"},
                            "bomba", ("sumergible", hp_txt(hp)), f"{hp_txt(hp)} achique"))
    for diam, hp in [(4, 0.5), (4, 0.75), (4, 1.5), (4, 2.0), (4, 3.0), (3, 0.5), (3, 0.75), (3, 1.0)]:
        fam["pozo"].append(f(f"BOM-POZ{diam}-{HP[hp].replace('/', '').replace('-', '')}",
                             f"Bomba para pozo {diam} pulg {hp_txt(hp)}", cat, "HidroBrío",
                             (5200 + 3400 * hp) * (0.9 if diam == 3 else 1),
                             f"Bomba sumergible multietapas de {diam} pulgadas y {hp_txt(hp)} para pozos profundos. "
                             "Requiere control de arranque y cable sumergible.",
                             {"Potencia": hp_txt(hp), "Tipo": "Sumergible multietapas", "Voltaje": "220 V",
                              "Material": "Acero inoxidable", "Diámetro": f"{diam} pulg",
                              "Profundidad máxima": f"{int(40 + 45 * hp)} m"},
                             "bomba", ("pozo", hp_txt(hp)), f"Pozo {diam} pulg {hp_txt(hp)}"))
    for hp, cuerpo in combinar([0.5, 0.75, 1.0, 1.5], ["hierro", "acero inoxidable"]):
        fam["auto"].append(f(f"BOM-JET-{HP[hp].replace('/', '').replace('-', '')}-{'FE' if cuerpo == 'hierro' else 'IX'}",
                             f"Bomba autocebante tipo jet {hp_txt(hp)} cuerpo de {cuerpo}", cat, "HidroBrío",
                             (1500 + 1600 * hp) * (1.3 if cuerpo != "hierro" else 1),
                             f"Bomba autocebante tipo jet de {hp_txt(hp)} para succionar desde pozos someros o "
                             "cisternas profundas sin cebado constante.",
                             {"Potencia": hp_txt(hp), "Tipo": "Autocebante jet", "Voltaje": "127/220 V",
                              "Material": f"Cuerpo de {cuerpo}", "Succión máxima": "8 m"},
                             "bomba", ("periferica_grande", hp_txt(hp)), f"{hp_txt(hp)} jet"))
    for watts, rosca in combinar([40, 65, 95], ["1/2", "3/4"]):
        fam["rec"].append(f(f"BOM-REC-{watts}-{rosca.replace('/', '')}",
                            f"Bomba de recirculación {watts} W rosca {rosca} pulg", cat, "Fluvia", 1300 + 14 * watts,
                            f"Bomba de recirculación de {watts} W para agua caliente: elimina la espera en regaderas "
                            "lejanas al calentador.",
                            {"Potencia": f"{watts} W", "Tipo": "Recirculación", "Voltaje": "127 V",
                             "Material": "Cuerpo de bronce", "Conexión": f"{rosca} pulg",
                             "Temperatura máxima": "95 °C"},
                            "bomba", ("periferica", f"{watts} W"), f"Recirculación {watts} W"))
    for watts in [120, 200, 300, 500, 750, 1000]:
        fam["sol"].append(f(f"BOM-SOL-{watts}", f"Bomba solar sumergible {watts} W", cat, "CaudalSur", 2500 + 9 * watts,
                            f"Bomba sumergible de corriente directa de {watts} W para sistemas fotovoltaicos de riego "
                            "o abrevaderos. Paneles no incluidos.",
                            {"Potencia": f"{watts} W", "Tipo": "Sumergible solar", "Voltaje": "24–48 V CD",
                             "Material": "Acero inoxidable", "Caudal máximo": f"{int(watts * 0.12)} L/min"},
                            "bomba", ("sumergible", f"{watts} W"), f"Solar {watts} W"))
    for watts in [20, 40, 60, 90]:
        fam["fue"].append(f(f"BOM-FUE-{watts}", f"Bomba para fuente y estanque {watts} W", cat, "Fluvia", 450 + 11 * watts,
                            f"Bomba sumergible de {watts} W para fuentes, estanques y recirculación de agua decorativa.",
                            {"Potencia": f"{watts} W", "Tipo": "Sumergible de fuente", "Voltaje": "127 V",
                             "Material": "Termoplástico", "Caudal máximo": f"{watts * 25} L/h"},
                            "bomba", ("sumergible", f"{watts} W"), f"Fuente {watts} W"))
    for hp, etapas in combinar([0.75, 1.0, 1.5, 2.0], [4, 5]):
        fam["multi"].append(f(f"BOM-MLT-{HP[hp].replace('/', '').replace('-', '')}-{etapas}E",
                              f"Bomba multietapa horizontal {hp_txt(hp)} {etapas} etapas", cat, "HidroBrío",
                              2600 + 2300 * hp + 180 * etapas,
                              f"Bomba multietapa horizontal de {hp_txt(hp)} y {etapas} impulsores para alta presión "
                              "en edificios o riego por aspersión.",
                              {"Potencia": hp_txt(hp), "Tipo": "Multietapa horizontal", "Voltaje": "127/220 V",
                               "Material": "Acero inoxidable", "Etapas": str(etapas)},
                              "bomba", ("centrifuga", hp_txt(hp)), f"{hp_txt(hp)} {etapas} etapas"))
    for caudal in ["3.0", "4.5", "6.0"]:
        fam["dia"].append(f(f"BOM-DIA-{caudal.replace('.', '')}", f"Bomba de diafragma 12 V {caudal} L/min", cat,
                            "CaudalSur", 700 + 160 * float(caudal),
                            f"Bomba de diafragma de 12 V y {caudal} L/min para casas rodantes, rociadores y "
                            "sistemas pequeños con batería.",
                            {"Potencia": "12 V CD", "Tipo": "Diafragma", "Voltaje": "12 V CD",
                             "Material": "Polipropileno", "Caudal máximo": f"{caudal} L/min"},
                            "bomba", ("periferica", f"{caudal} L/min"), f"Diafragma {caudal} L/min"))
    return list(fam.values())


# -------------------------------------------------------------------- presurizadores
def _presurizadores(f):
    cat = "Presurizadores"
    tanque, variable, control, hidro, baja = [], [], [], [], []
    for hp, litros in combinar([0.5, 0.75, 1.0, 1.5], [8, 19, 24, 50]):
        if hp == 0.5 and litros == 24:
            continue
        tanque.append(f(f"PRE-TQ-{HP[hp].replace('/', '').replace('-', '')}-{litros:03d}",
                        f"Presurizador {HP[hp]} HP con tanque {litros} L", cat, "HidroBrío",
                        2900 + 2300 * hp + 38 * litros,
                        f"Equipo presurizador de {HP[hp]} HP con tanque precargado de {litros} litros: mantiene "
                        "presión constante en regaderas y llaves.",
                        {"Potencia": f"{HP[hp]} HP", "Tanque": f"{litros} L", "Presión de trabajo": "20–40 psi",
                         "Material": "Bomba de hierro, tanque de acero", "Voltaje": "127 V"},
                        "presurizador", ("tanque24",), f"{HP[hp]} HP · {litros} L"))
    for hp, modelo in combinar([0.5, 0.75, 1.0, 1.5, 2.0], ["Compacto", "Pro"]):
        if hp == 1.0 and modelo == "Compacto":
            continue
        variable.append(f(f"PRE-VV-{HP[hp].replace('/', '').replace('-', '')}-{modelo[:2].upper()}",
                          f"Presurizador de velocidad variable {HP[hp]} HP modelo {modelo}", cat, "HidroBrío",
                          (8200 + 4700 * hp) * (1.18 if modelo == "Pro" else 1),
                          f"Presurizador con variador de frecuencia de {HP[hp]} HP que ajusta la velocidad a la demanda."
                          + (" Pantalla con diagnóstico y protección contra marcha en seco." if modelo == "Pro" else ""),
                          {"Potencia": f"{HP[hp]} HP", "Control": "Variador de frecuencia",
                           "Presión de trabajo": "Ajustable 15–60 psi", "Material": "Acero inoxidable",
                           "Modelo": modelo},
                          "presurizador", ("variable",), f"{HP[hp]} HP {modelo}"))
    for medida, mano in combinar(["1", "1-1/4"], [False, True]):
        if medida == "1" and not mano:
            continue
        control.append(f(f"PRE-CTL-{D[medida][1]}-{'MA' if mano else 'SM'}",
                         f"Control electrónico de presión {medida} pulg" + (" con manómetro" if mano else ""), cat,
                         "Válvex", 1300 + (220 if mano else 0) + (180 if medida != "1" else 0),
                         "Controlador que arranca la bomba al abrir una llave y la apaga al cerrarla, con protección "
                         "contra marcha en seco.",
                         {"Conexión": f"{medida} pulg macho", "Presión de arranque": "1.5 bar",
                          "Material": "Policarbonato y latón", "Voltaje": "127/220 V",
                          "Manómetro": "Sí" if mano else "No"},
                         "presurizador", ("control",), f"Control {medida} pulg"))
    for litros, posicion in combinar([8, 19, 24, 35, 50, 80, 100, 150], ["vertical", "horizontal"]):
        if litros == 50 and posicion == "vertical":
            continue
        hidro.append(f(f"PRE-HN-{litros:03d}-{posicion[0].upper()}",
                       f"Tanque hidroneumático {litros} L {posicion}", cat, "Válvex", 900 + 31 * litros,
                       f"Tanque hidroneumático {posicion} de {litros} litros con membrana intercambiable; reduce los "
                       "arranques de la bomba.",
                       {"Capacidad": f"{litros} L", "Precarga": "1.5 bar", "Presión máxima": "8 bar",
                        "Material": "Acero al carbono con membrana EPDM", "Posición": posicion.capitalize()},
                       "presurizador", ("hidro",), f"{litros} L {posicion}"))
    for watts in [90, 120, 150, 260]:
        baja.append(f(f"PRE-CAL-{watts}", f"Presurizador para calentador {watts} W", cat, "Fluvia", 1500 + 9 * watts,
                      f"Presurizador compacto de {watts} W para casas con baja presión que necesitan encender el "
                      "calentador de paso.",
                      {"Potencia": f"{watts} W", "Presión de trabajo": "Hasta 1.5 bar", "Material": "Bronce y aluminio",
                       "Voltaje": "127 V"},
                      "presurizador", ("tanque24",), f"Calentador {watts} W"))
    return [tanque, variable, control, hidro, baja]


# --------------------------------------------------------------------------- tuberías
def _tuberias(f):
    cat = "Tuberías PVC y CPVC"
    fam = []

    def grosor(pulg):
        return min(18 + pulg * 15, 80)

    lista = []
    for medida, largo in combinar(["1/2", "3/4", "1", "1-1/4", "1-1/2", "2", "2-1/2", "3", "4", "6"],
                                  ["3 m", "6 m"]):
        if largo == "6 m" and medida in ("1/2", "3/4", "1"):
            continue   # TUB-PVC12, TUB-PVC34 y TUB-PVC1 ya existen
        t, c, v = D[medida]
        lista.append(f(f"TUB-PVC40-{c}-{largo[0]}M", f"Tubo PVC hidráulico cédula 40 {t} pulg, {largo}", cat, "Tubonorte",
                       (40 + 120 * v ** 1.35) * (0.55 if largo == "3 m" else 1),
                       f"Tubo de PVC hidráulico cédula 40 de {t} pulgadas para agua fría a presión. Unión cementada.",
                       {"Diámetro": f"{t} pulg", "Material": "PVC", "Cédula": "40", "Largo": largo,
                        "Presión máxima": "Según cédula y diámetro"},
                       "tubo", (PVC, grosor(v), f"PVC {largo}", False), f"PVC C40 {t} pulg {largo}"))
    fam.append(lista)
    lista = []
    for medida in ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2", "2-1/2", "3", "4", "6"]:
        t, c, v = D[medida]
        lista.append(f(f"TUB-PVC80-{c}", f"Tubo PVC hidráulico cédula 80 {t} pulg, 6 m", cat, "Tubonorte",
                       70 + 190 * v ** 1.35,
                       f"Tubo de PVC cédula 80 de {t} pulgadas, pared gruesa para mayor presión o instalaciones expuestas.",
                       {"Diámetro": f"{t} pulg", "Material": "PVC", "Cédula": "80", "Largo": "6 m"},
                       "tubo", ("#DDE3E5", grosor(v), "PVC C80 6 m", False), f"PVC C80 {t} pulg"))
    fam.append(lista)
    lista = []
    for medida, largo in combinar(["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], ["3 m", "6 m"]):
        if largo == "3 m" and medida in ("1/2", "3/4"):
            continue   # TUB-CP12 y TUB-CP34 ya existen
        t, c, v = D[medida]
        lista.append(f(f"TUB-CPVC-{c}-{largo[0]}M", f"Tubo CPVC agua caliente {t} pulg, {largo}", cat, "Tubonorte",
                       (60 + 190 * v ** 1.3) * (0.55 if largo == "3 m" else 1),
                       f"Tubo de CPVC de {t} pulgadas para agua caliente y fría hasta 82 °C. Unión con cemento para CPVC.",
                       {"Diámetro": f"{t} pulg", "Material": "CPVC", "Largo": largo, "Temperatura máxima": "82 °C"},
                       "tubo", (CPVC, grosor(v), f"CPVC {largo}", False), f"CPVC {t} pulg {largo}"))
    fam.append(lista)
    lista = []
    for medida, largo, campana in combinar(["1-1/2", "2", "3", "4", "6"], ["3 m", "6 m"], [True, False]):
        if (medida, largo, campana) == ("4", "6 m", False):
            continue   # TUB-SAN4 ya existe
        t, c, v = D[medida]
        lista.append(f(f"TUB-SAN-{c}-{largo[0]}M-{'CB' if campana else 'LS'}",
                       f"Tubo PVC sanitario {t} pulg, {largo}" + (" con campana" if campana else " liso"), cat,
                       "Tubonorte", (35 + 85 * v ** 1.2) * (0.55 if largo == "3 m" else 1) * (1.08 if campana else 1),
                       f"Tubo de PVC sanitario de {t} pulgadas para drenaje sin presión."
                       + (" Un extremo con campana para unir sin cople." if campana else " Extremos lisos."),
                       {"Diámetro": f"{t} pulg", "Material": "PVC sanitario", "Largo": largo,
                        "Extremo": "Campana" if campana else "Liso", "Uso": "Drenaje sin presión"},
                       "tubo", ("#E8ECEE", grosor(v), f"Sanitario {largo}", campana), f"Sanitario {t} pulg {largo}"))
    fam.append(lista)
    lista = []
    for mm, pn in combinar([20, 25, 32, 40, 50, 63], ["PN16", "PN20"]):
        lista.append(f(f"TUB-PPR-{mm}-{pn}", f"Tubo PPR termofusión {mm} mm {pn}, 4 m", cat, "Tubonorte",
                       (40 + 5.2 * mm ** 1.25) * (1.15 if pn == "PN20" else 1),
                       f"Tubo de polipropileno PPR de {mm} mm para unión por termofusión; {pn} indica la clase de "
                       "presión nominal del fabricante ficticio.",
                       {"Diámetro": f"{mm} mm", "Material": "Polipropileno PPR", "Presión nominal": pn, "Largo": "4 m"},
                       "tubo", (PPR, min(14 + mm * 0.9, 72), f"PPR {pn} 4 m", False), f"PPR {mm} mm {pn}"))
    fam.append(lista)
    lista = []
    for tipo, medida, largo in combinar(["M", "L", "K"], ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], ["3 m", "6.1 m"]):
        t, c, v = D[medida]
        lista.append(f(f"TUB-CU{tipo}-{c}-{'3M' if largo == '3 m' else '6M'}",
                       f"Tubo de cobre tipo {tipo} {t} pulg, {largo}", cat, "Tubonorte",
                       (220 + 690 * v ** 1.3) * {"M": 1, "L": 1.35, "K": 1.6}[tipo] * (0.52 if largo == "3 m" else 1),
                       f"Tubo rígido de cobre tipo {tipo} de {t} pulgadas para agua fría y caliente. Unión por "
                       "soldadura." + {"M": "", "L": " Pared más gruesa que el tipo M.",
                                    "K": " Pared gruesa para líneas enterradas o de alta presión."}[tipo],
                       {"Diámetro": f"{t} pulg", "Material": "Cobre", "Tipo": tipo, "Largo": largo},
                       "tubo", (COBRE, grosor(v), f"Cobre {tipo} {largo}", False), f"Cobre {tipo} {t} pulg {largo}"))
    fam.append(lista)
    lista = []
    for medida, rollo in combinar(["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], [50, 100]):
        t, c, v = D[medida]
        lista.append(f(f"TUB-POL-{c}-{rollo:03d}", f"Manguera de polietileno {t} pulg, rollo {rollo} m", cat,
                       "Tubonorte", (180 + 520 * v ** 1.3) * rollo / 50,
                       f"Manguera de polietileno negro de {t} pulgadas en rollo de {rollo} m para conducción de agua "
                       "y riego.",
                       {"Diámetro": f"{t} pulg", "Material": "Polietileno", "Largo": f"{rollo} m", "Uso": "Agua fría y riego"},
                       "tubo", (NEGRO, grosor(v), f"Rollo {rollo} m", False), f"Polietileno {t} pulg {rollo} m"))
    fam.append(lista)
    lista = []
    for medida, rollo, tipo in combinar(["1/2", "3/4", "1"], [50, 100], ["PEX-A", "PEX-AL-PEX"]):
        t, c, v = D[medida]
        lista.append(f(f"TUB-{tipo.replace('-', '')}-{c}-{rollo:03d}", f"Tubo {tipo} {t} pulg, rollo {rollo} m", cat,
                       "Tubonorte", (420 + 980 * v ** 1.2) * rollo / 50 * (1.3 if "AL" in tipo else 1),
                       f"Tubo flexible {tipo} de {t} pulgadas para agua fría y caliente con conexiones de compresión "
                       "o prensado.",
                       {"Diámetro": f"{t} pulg", "Material": tipo, "Largo": f"{rollo} m", "Temperatura máxima": "95 °C"},
                       "tubo", ("#D94F4F" if tipo == "PEX-A" else "#E5E5E5", grosor(v), f"{tipo} {rollo} m", False),
                       f"{tipo} {t} pulg {rollo} m"))
    fam.append(lista)
    lista = []
    for medida in ["1-1/2", "2", "2-1/2", "3", "4", "6"]:
        t, c, v = D[medida]
        lista.append(f(f"TUB-RD26-{c}", f"Tubo PVC hidráulico RD-26 {t} pulg, 6 m", cat, "Tubonorte",
                       60 + 105 * v ** 1.35,
                       f"Tubo de PVC hidráulico RD-26 de {t} pulgadas para líneas de conducción y redes de "
                       "distribución. Relación diámetro/espesor constante.",
                       {"Diámetro": f"{t} pulg", "Material": "PVC", "Serie": "RD-26", "Largo": "6 m"},
                       "tubo", ("#EEF1F2", grosor(v), "PVC RD-26 6 m", False), f"RD-26 {t} pulg"))
    fam.append(lista)
    lista = []
    for medida in ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"]:
        t, c, v = D[medida]
        lista.append(f(f"TUB-GAL-{c}", f"Tubo galvanizado cédula 40 {t} pulg, 6.4 m", cat, "Tubonorte",
                       300 + 820 * v ** 1.3,
                       f"Tubo de acero galvanizado cédula 40 de {t} pulgadas, roscado en ambos extremos.",
                       {"Diámetro": f"{t} pulg", "Material": "Acero galvanizado", "Cédula": "40", "Largo": "6.4 m"},
                       "tubo", (GALV, grosor(v), "Galvanizado 6.4 m", False), f"Galvanizado {t} pulg"))
    fam.append(lista)
    lista = []
    for mm, rollo in combinar([16, 20, 25, 32, 40], [100, 200]):
        lista.append(f(f"TUB-HDPE-{mm}-{rollo:03d}", f"Tubo HDPE para agua {mm} mm, rollo {rollo} m", cat, "Tubonorte",
                       (8 + 0.42 * mm ** 1.3) * rollo,
                       f"Tubo de polietileno de alta densidad de {mm} mm en rollo de {rollo} m para líneas de "
                       "conducción y riego.",
                       {"Diámetro": f"{mm} mm", "Material": "Polietileno de alta densidad", "Largo": f"{rollo} m"},
                       "tubo", (NEGRO, min(14 + mm, 70), f"HDPE {rollo} m", False), f"HDPE {mm} mm {rollo} m"))
    fam.append(lista)
    return fam


# ----------------------------------------------------------------------- conexiones
TIPOS_CONEXION = [
    ("codo 90°", "CD90", "codo"), ("codo 45°", "CD45", "codo45"), ("tee", "TEE", "tee"),
    ("cople", "CPL", "cople"), ("tapón capa", "TAP", "tapon"), ("tuerca unión", "TU", "union"),
    ("adaptador macho", "AM", "adaptador"), ("adaptador hembra", "AH", "adaptador_hembra"),
    ("cruz", "CRZ", "cruz"), ("reducción bushing", "RB", "reduccion"),
]
MATERIALES_CONEXION = [
    ("PVC", "PVC", PVC, ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2", "2-1/2", "3", "4"], 1.0, "cementar"),
    ("CPVC", "CPV", CPVC, ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], 1.6, "cementar con cemento para CPVC"),
    ("cobre", "CU", COBRE, ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], 3.4, "soldar"),
    ("galvanizado", "GAL", GALV, ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], 2.6, "roscar"),
]


def _conexiones(f):
    cat = "Conexiones hidráulicas"
    familias = []
    for material, cod_m, color, medidas, factor, union in MATERIALES_CONEXION:
        lista = []
        for (tipo, cod_t, figura), medida in combinar(TIPOS_CONEXION, medidas):
            if tipo == "cruz" and material != "PVC":
                continue
            if tipo in ("adaptador macho", "adaptador hembra") and material == "galvanizado":
                continue
            t, c, v = D[medida]
            if tipo == "reducción bushing":
                idx = ORDEN_D.index(medida)
                menor = ORDEN_D[idx - 1] if idx > 2 else None
                if not menor:
                    continue
                nombre = f"Reducción bushing {material} {t} x {menor} pulg"
                sku = f"CON-{cod_t}-{cod_m}-{c}X{D[menor][1]}"
                rotulo = f"{material} {t} x {menor}"
            else:
                nombre = f"{tipo[0].upper()}{tipo[1:]} {material} {t} pulg"
                sku = f"CON-{cod_t}-{cod_m}-{c}"
                rotulo = f"{material} {t} pulg"
            base = {"codo 90°": 9, "codo 45°": 9, "tee": 12, "cople": 6, "tapón capa": 5, "tuerca unión": 28,
                    "adaptador macho": 7, "adaptador hembra": 8, "cruz": 18, "reducción bushing": 7}[tipo]
            specs = {"Diámetro": f"{t} pulg", "Material": material.capitalize() if material != "PVC" else "PVC",
                     "Unión": union.capitalize()}
            if tipo.startswith("codo"):
                specs["Ángulo"] = tipo.split()[1]
            lista.append(f(sku, nombre, cat, "Válvex" if material in ("cobre", "galvanizado") else "Tubonorte",
                           base * factor * (0.6 + v ** 1.45),
                           f"{tipo[0].upper()}{tipo[1:]} de {material} de {t} pulgadas para unir por {union}. "
                           "Pieza individual para instalaciones hidráulicas residenciales.",
                           specs, "conexion", (figura, color, None), rotulo))
        familias.append(lista)
    lista = []
    for mm, (tipo, cod_t, figura) in combinar([20, 25, 32, 40, 50, 63], TIPOS_CONEXION[:8]):
        if tipo.startswith("adaptador"):
            nombre = f"{tipo[0].upper()}{tipo[1:]} PPR {mm} mm x rosca metálica"
        else:
            nombre = f"{tipo[0].upper()}{tipo[1:]} PPR {mm} mm"
        lista.append(f(f"CON-{cod_t}-PPR-{mm}", nombre, cat, "Tubonorte",
                       (12 + 0.9 * mm) * (2.6 if tipo.startswith("adaptador") or tipo == "tuerca unión" else 1),
                       f"{tipo[0].upper()}{tipo[1:]} de polipropileno PPR de {mm} mm para unión por termofusión.",
                       {"Diámetro": f"{mm} mm", "Material": "Polipropileno PPR", "Unión": "Termofusión"},
                       "conexion", (figura, PPR, None), f"PPR {mm} mm"))
    familias.append(lista)
    lista = []
    for medida, piezas, (tipo, cod_t, figura) in combinar(["1/2", "3/4"], [10, 25], TIPOS_CONEXION[:4]):
        if (medida, piezas, cod_t) == ("1/2", 10, "CD90"):
            continue   # CON-CD12 ya existe
        t, c, v = D[medida]
        lista.append(f(f"CON-{cod_t}-PVC-{c}-P{piezas}", f"{tipo[0].upper()}{tipo[1:]} PVC {t} pulg (paquete de {piezas})",
                       cat, "Tubonorte", 6.5 * piezas * (0.6 + v ** 1.45) * 0.85,
                       f"Paquete de {piezas} piezas de {tipo} de PVC de {t} pulgadas para obra.",
                       {"Diámetro": f"{t} pulg", "Material": "PVC", "Piezas": str(piezas), "Unión": "Cementar"},
                       "conexion", (figura, PVC, str(piezas)), f"PVC {t} pulg x{piezas}"))
    familias.append(lista)
    return familias


# ------------------------------------------------------------------------- válvulas
def _valvulas(f):
    cat = "Válvulas y llaves de paso"
    fam = []

    def serie(prefijo, nombre_fmt, medidas, marca, base, exp, material, descripcion, figura, extra=None,
              rotulo_fmt="{t} pulg", excluir=()):
        lista = []
        for medida in medidas:
            if medida in excluir:
                continue
            t, c, v = D[medida]
            specs = {"Diámetro": f"{t} pulg", "Material": material}
            specs.update(extra or {})
            lista.append(f(f"{prefijo}-{c}", nombre_fmt.format(t=t), cat, marca, base * (0.5 + v ** exp),
                           descripcion.format(t=t), specs, "valvula", (figura,), rotulo_fmt.format(t=t)))
        return lista

    todos = ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"]
    for extremo, cod in [("cementar", "CE"), ("roscar", "RO")]:
        fam.append(serie(f"VAL-ESP-{cod}", "Válvula de esfera PVC {t} pulg para " + extremo,
                         ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2", "2-1/2", "3", "4"], "Válvex", 70, 1.5, "PVC",
                         "Válvula de esfera de PVC de {t} pulgadas, cierre de 1/4 de vuelta, extremos para " + extremo + ".",
                         "esfera_pvc", {"Extremos": extremo.capitalize()},
                         excluir=("1/2",) if cod == "CE" else ()))
    for manija, cod in [("palanca", "PA"), ("mariposa", "MA")]:
        fam.append(serie(f"VAL-ESL-{cod}", "Válvula de esfera de latón {t} pulg manija de " + manija,
                         ["1/4", "3/8", "1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], "Válvex", 210, 1.6, "Latón forjado",
                         "Válvula de esfera de latón forjado de {t} pulgadas con manija de " + manija +
                         ", paso completo y rosca hembra.", "esfera_laton", {"Accionamiento": manija.capitalize()},
                         excluir=("1",) if cod == "PA" else ()))
    fam.append(serie("VAL-ESI", "Válvula de esfera de acero inoxidable {t} pulg", todos + ["2-1/2", "3"], "Válvex", 480, 1.6,
                     "Acero inoxidable", "Válvula de esfera de acero inoxidable de {t} pulgadas para agua con "
                     "sedimentos o instalaciones expuestas.", "esfera_laton"))
    fam.append(serie("VAL-ESU", "Válvula de esfera de latón {t} pulg con tuerca unión", todos, "Válvex", 330, 1.6,
                     "Latón forjado", "Válvula de esfera con tuerca unión integrada de {t} pulgadas: permite retirar "
                     "equipos sin cortar tubo.", "esfera_laton"))
    fam.append(serie("VAL-ESC", "Válvula de esfera CPVC {t} pulg", todos, "Válvex", 120, 1.5, "CPVC",
                     "Válvula de esfera de CPVC de {t} pulgadas para líneas de agua caliente.", "esfera_pvc"))
    fam.append(serie("VAL-CHC", "Válvula check columpio de bronce {t} pulg",
                     ["1/2", "3/4", "1-1/4", "1-1/2", "2", "2-1/2", "3"], "Válvex", 300, 1.6, "Bronce",
                     "Válvula check de columpio de {t} pulgadas que impide el regreso del agua a la bomba.", "check",
                     {"Tipo": "Columpio"}))
    fam.append(serie("VAL-CHR", "Válvula check de resorte {t} pulg", todos + ["2-1/2", "3"], "Válvex", 260, 1.6, "Latón",
                     "Válvula check de resorte de {t} pulgadas que funciona en cualquier posición.", "check",
                     {"Tipo": "Resorte"}))
    fam.append(serie("VAL-CHP", "Válvula check PVC {t} pulg", todos, "Válvex", 110, 1.5, "PVC",
                     "Válvula check de PVC de {t} pulgadas para descargas de bombas en líneas de PVC.", "check",
                     {"Tipo": "Disco"}))
    fam.append(serie("VAL-CHS", "Válvula check de cobre soldable {t} pulg", todos, "Válvex", 290, 1.6, "Cobre y bronce",
                     "Válvula check de {t} pulgadas con extremos para soldar en tubería de cobre.", "check",
                     {"Tipo": "Columpio soldable"}))
    fam.append(serie("VAL-CMB", "Válvula de compuerta de bronce {t} pulg",
                     ["1/2", "1", "1-1/4", "1-1/2", "2", "2-1/2", "3"], "Válvex", 230, 1.6, "Bronce",
                     "Válvula de compuerta de bronce de {t} pulgadas con volante, para aislar tramos completos.",
                     "compuerta", {"Accionamiento": "Volante"}))
    fam.append(serie("VAL-GLB", "Válvula de globo de bronce {t} pulg", todos + ["2-1/2"], "Válvex", 280, 1.6, "Bronce",
                     "Válvula de globo de bronce de {t} pulgadas para regular el caudal.", "compuerta",
                     {"Accionamiento": "Volante"}))
    lista = []
    for salida, acabado, vueltas in combinar(["3/8", "1/2"], ["cromo", "plástico"], ["1/4 de vuelta", "multivuelta"]):
        if salida == "3/8" and acabado == "cromo" and vueltas == "multivuelta":
            continue   # VAL-AN12 ya existe
        lista.append(f(f"VAL-ANG-12{D[salida][1]}-{acabado[:2].upper()}-{'Q' if vueltas.startswith('1/4') else 'M'}",
                       f"Llave angular 1/2 x {salida} pulg {acabado} {vueltas}", cat, "Válvex",
                       (110 if acabado == "cromo" else 60) * (1.2 if vueltas.startswith("1/4") else 1),
                       f"Llave angular de {acabado} para alimentar lavabo o WC; cierre {vueltas}.",
                       {"Entrada": "1/2 pulg", "Salida": f"{salida} pulg", "Material": f"Latón {acabado}"
                        if acabado == "cromo" else "Plástico ABS", "Cierre": vueltas},
                       "valvula", ("angular",), f"1/2 x {salida} {acabado}"))
    fam.append(lista)
    fam.append(serie("VAL-RED", "Válvula reductora de presión {t} pulg", ["1/2", "3/4", "1"], "Válvex", 900, 1.4, "Latón",
                     "Válvula que reduce y estabiliza la presión de la red a un valor ajustable para proteger "
                     "llaves y calentadores.", "esfera_laton", {"Rango": "1.5–6 bar"}))
    fam.append(serie("VAL-ALV", "Válvula de alivio de presión {t} pulg", ["1/2", "3/4"], "Válvex", 380, 1.4, "Latón",
                     "Válvula de seguridad de {t} pulgadas que libera presión excesiva en calentadores y tanques.",
                     "check", {"Apertura": "8 bar"}))
    lista = []
    for medida, material in combinar(["1", "1-1/4", "1-1/2", "2"], ["latón", "PVC"]):
        t, c, v = D[medida]
        lista.append(f(f"VAL-PIE-{c}-{'LT' if material == 'latón' else 'PV'}", f"Válvula de pie {material} {t} pulg",
                       cat, "Válvex", (200 if material == "latón" else 90) * (0.5 + v ** 1.5),
                       f"Válvula de pie (pichancha) de {material} de {t} pulgadas con canastilla: mantiene cebada la "
                       "succión de la bomba.",
                       {"Diámetro": f"{t} pulg", "Material": material.capitalize() if material != "PVC" else "PVC",
                        "Incluye": "Canastilla"}, "valvula", ("check",), f"Pie {t} pulg"))
    fam.append(lista)
    lista = []
    for medida, acabado in combinar(["1/2", "3/4"], ["latón", "cromo"]):
        t, c, v = D[medida]
        lista.append(f(f"VAL-NAR-{c}-{acabado[:2].upper()}", f"Llave de nariz {acabado} {t} pulg", cat, "Válvex",
                       (95 if acabado == "latón" else 140) * (0.5 + v),
                       f"Llave de nariz de {acabado} de {t} pulgadas para jardín o lavadero, con rosca para manguera.",
                       {"Diámetro": f"{t} pulg", "Material": "Latón" + (" cromado" if acabado == "cromo" else "")},
                       "valvula", ("angular",), f"Nariz {t} {acabado}"))
    fam.append(lista)
    fam.append(serie("VAL-MRP", "Válvula mariposa PVC {t} pulg", ["2", "3", "4"], "Válvex", 420, 1.3, "PVC",
                     "Válvula mariposa de PVC de {t} pulgadas con palanca para líneas de gran diámetro.",
                     "compuerta"))
    lista = []
    for medida, volt in combinar(["1/2", "3/4", "1"], ["24 V CA", "127 V CA"]):
        t, c, v = D[medida]
        lista.append(f(f"VAL-SOL-{c}-{volt[:3].strip()}", f"Válvula solenoide {t} pulg {volt}", cat, "Válvex",
                       420 * (0.6 + v), f"Electroválvula normalmente cerrada de {t} pulgadas y bobina de {volt} para "
                       "riego automático o control de llenado.",
                       {"Diámetro": f"{t} pulg", "Material": "Latón y nylon", "Voltaje": volt},
                       "valvula", ("check",), f"Solenoide {t} {volt[:3].strip()} V"))
    fam.append(lista)
    lista = []
    for mm in [20, 25, 32, 40, 50, 63]:
        lista.append(f(f"VAL-PPR-{mm}", f"Válvula de esfera PPR {mm} mm", cat, "Válvex", 120 + 4.5 * mm,
                       f"Válvula de esfera de PPR de {mm} mm para termofusión, cuerpo con esfera de latón.",
                       {"Diámetro": f"{mm} mm", "Material": "Polipropileno PPR", "Unión": "Termofusión"},
                       "valvula", ("esfera_pvc",), f"PPR {mm} mm"))
    fam.append(lista)
    fam.append(serie("VAL-AIR", "Válvula eliminadora de aire {t} pulg", ["1/2", "3/4", "1"], "Válvex", 260, 1.3, "Latón",
                     "Válvula que expulsa el aire acumulado en líneas de agua para evitar golpes de ariete.",
                     "check"))
    fam.append(serie("VAL-MED", "Llave de paso para medidor {t} pulg con candado", ["1/2", "3/4"], "Válvex", 240, 1.3,
                     "Bronce", "Llave de paso de bronce de {t} pulgadas para toma domiciliaria, con orejas para candado.",
                     "esfera_laton"))
    fam.append(serie("VAL-TER", "Válvula termostática mezcladora {t} pulg", ["1/2", "3/4"], "Válvex", 1150, 1.2,
                     "Latón", "Válvula termostática de {t} pulgadas que mezcla agua fría y caliente a temperatura fija.",
                     "angular"))
    fam.append(serie("VAL-FLC", "Válvula de flotador de latón {t} pulg para cisterna", ["1/2", "3/4", "1"], "Válvex",
                     320, 1.4, "Latón", "Válvula de flotador de latón de {t} pulgadas para llenado automático de "
                     "cisternas de alto caudal.", "esfera_laton"))
    fam.append(serie("VAL-CHV", "Válvula check vertical PVC {t} pulg", ["1", "1-1/2", "2"], "Válvex", 140, 1.4, "PVC",
                     "Válvula check vertical de PVC de {t} pulgadas para descargas de bombas sumergibles.", "check"))
    return fam


# --------------------------------------------------------------------------- filtros
def _filtros(f):
    cat = "Filtros de agua"
    fam = []
    lista = []
    for micras, largo, formato in combinar([1, 5, 20, 50], [10, 20], ["estándar", "Big Blue"]):
        if micras == 5 and largo == 10 and formato == "estándar":
            continue
        lista.append(f(f"FIL-SED-{micras:02d}-{largo}-{'BB' if formato == 'Big Blue' else 'ST'}",
                       f"Cartucho de sedimentos {micras} micras {largo} pulg {formato}", cat, "PuraGota",
                       (75 + 5 * largo) * (2.1 if formato == "Big Blue" else 1) * (1.15 if micras == 1 else 1),
                       f"Cartucho de polipropileno soplado de {micras} micras y {largo} pulgadas, formato {formato}, "
                       "que retiene arena, óxido y partículas.",
                       {"Material": "Polipropileno", "Retención": f"{micras} micras", "Tamaño": f"{largo} pulg",
                        "Formato": formato}, "filtro", ("sedimentos",), f"{micras} µm · {largo} pulg"))
    fam.append(lista)
    lista = []
    for tipo, largo, formato in combinar(["bloque", "granular"], [10, 20], ["estándar", "Big Blue"]):
        if tipo == "bloque" and largo == 10 and formato == "estándar":
            continue
        lista.append(f(f"FIL-CAR-{tipo[:2].upper()}-{largo}-{'BB' if formato == 'Big Blue' else 'ST'}",
                       f"Cartucho de carbón activado {tipo} {largo} pulg {formato}", cat, "PuraGota",
                       (140 + 11 * largo) * (2.0 if formato == "Big Blue" else 1),
                       f"Cartucho de carbón activado {tipo} de {largo} pulgadas que reduce cloro, olor y sabor.",
                       {"Material": "Carbón activado de coco", "Tipo": tipo.capitalize(), "Tamaño": f"{largo} pulg",
                        "Formato": formato}, "filtro", ("carbon",), f"Carbón {largo} pulg"))
    fam.append(lista)
    lista = []
    for largo, vaso, medida in combinar([10, 20], ["transparente", "azul"], ["1/2", "3/4", "1"]):
        lista.append(f(f"FIL-POR-{largo}-{vaso[:2].upper()}-{D[medida][1]}",
                       f"Portafiltro {largo} pulg vaso {vaso} {medida} pulg", cat, "PuraGota",
                       (240 + 9 * largo) * (1.1 if vaso == "azul" else 1) * (1 + 0.12 * D[medida][2]),
                       f"Carcasa para cartucho de {largo} pulgadas con vaso {vaso}, conexión de {medida} pulgada y "
                       "botón de alivio de presión.",
                       {"Material": "Polipropileno reforzado", "Tamaño": f"{largo} pulg", "Conexión": f"{medida} pulg",
                        "Vaso": vaso.capitalize()}, "filtro", ("sedimentos",), f"Carcasa {largo} pulg {medida}"))
    fam.append(lista)
    lista = []
    for medida, material in combinar(["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"], ["latón", "PVC"]):
        t, c, v = D[medida]
        lista.append(f(f"FIL-Y-{c}-{'LT' if material == 'latón' else 'PV'}", f"Filtro tipo Y de {material} {t} pulg",
                       cat, "Válvex", (160 if material == "latón" else 85) * (0.5 + v ** 1.4),
                       f"Filtro en Y de {material} de {t} pulgadas con malla de acero inoxidable desmontable para "
                       "proteger bombas y medidores.",
                       {"Diámetro": f"{t} pulg", "Material": material.capitalize() if material != "PVC" else "PVC",
                        "Malla": "Acero inoxidable"}, "filtro", ("entrada",), f"Y {material} {t} pulg"))
    fam.append(lista)
    lista = []
    for etapas, gpd in combinar([4, 5, 6], [50, 75, 100]):
        if etapas == 5 and gpd == 50:
            continue
        extra = " con remineralizador" if etapas == 6 else ""
        lista.append(f(f"FIL-RO-{etapas}E-{gpd:03d}", f"Sistema de ósmosis inversa {etapas} etapas {gpd} GPD{extra}",
                       cat, "PuraGota", 3500 + 450 * etapas + 14 * gpd,
                       f"Equipo de ósmosis inversa bajo tarja de {etapas} etapas con membrana de {gpd} galones por "
                       "día." + (" La sexta etapa añade minerales al agua." if etapas == 6 else ""),
                       {"Etapas": str(etapas), "Material": "Polipropileno y membrana TFC",
                        "Producción": f"{int(gpd * 3.785)} L/día", "Tanque": "12 L"},
                       "filtro", ("osmosis",), f"RO {etapas} etapas {gpd}"))
    fam.append(lista)
    lista = []
    for gpd in [50, 75, 100]:
        lista.append(f(f"FIL-MEM-{gpd:03d}", f"Membrana de ósmosis inversa {gpd} GPD", cat, "PuraGota", 520 + 6 * gpd,
                       f"Membrana de repuesto de {gpd} galones por día para equipos de ósmosis inversa residenciales.",
                       {"Material": "Película delgada TFC", "Producción": f"{int(gpd * 3.785)} L/día"},
                       "filtro", ("osmosis",), f"Membrana {gpd} GPD"))
    fam.append(lista)
    lista = []
    for gpm in [1, 6, 12]:
        lista.append(f(f"FIL-UV-{gpm:02d}", f"Esterilizador UV {gpm} GPM", cat, "PuraGota", 1900 + 260 * gpm,
                       f"Lámpara ultravioleta en cámara de acero inoxidable para {gpm} galones por minuto; complementa "
                       "la filtración (uso demostrativo).",
                       {"Material": "Acero inoxidable", "Caudal": f"{gpm} GPM", "Voltaje": "127 V"},
                       "filtro", ("carbon",), f"UV {gpm} GPM"))
    fam.append(lista)
    lista = []
    for pies in ["0.75", "1", "1.5", "2"]:
        lista.append(f(f"FIL-SUA-{pies.replace('.', '')}", f"Suavizador de agua {pies} pie³", cat, "PuraGota",
                       6500 + 4200 * float(pies),
                       f"Suavizador de resina de intercambio iónico de {pies} pie³ con válvula de regeneración "
                       "automática para agua dura.",
                       {"Material": "Resina catiónica", "Volumen de resina": f"{pies} pie³", "Regeneración": "Automática"},
                       "filtro", ("sedimentos",), f"Suavizador {pies} pie³"))
    fam.append(lista)
    lista = []
    for medida in ["8 x 44", "10 x 54"]:
        lista.append(f(f"FIL-ARE-{medida.replace(' x ', 'X')}", f"Filtro de lecho de arena sílice {medida} pulg", cat,
                       "PuraGota", 5200 if medida.startswith("8") else 7400,
                       f"Tanque de {medida} pulgadas con lecho de arena sílice y válvula de retrolavado para turbidez.",
                       {"Material": "Fibra de vidrio y arena sílice", "Tanque": f"{medida} pulg"},
                       "filtro", ("sedimentos",), f"Arena {medida}"))
    fam.append(lista)
    lista = []
    for largo, formato in combinar([10, 20], ["estándar", "Big Blue"]):
        lista.append(f(f"FIL-RES-{largo}-{'BB' if formato == 'Big Blue' else 'ST'}",
                       f"Cartucho de resina para dureza {largo} pulg {formato}", cat, "PuraGota",
                       (260 + 14 * largo) * (1.9 if formato == "Big Blue" else 1),
                       f"Cartucho de resina de {largo} pulgadas formato {formato} que reduce el sarro en regaderas y "
                       "calentadores.",
                       {"Material": "Resina de intercambio iónico", "Tamaño": f"{largo} pulg", "Formato": formato},
                       "filtro", ("carbon",), f"Resina {largo} pulg"))
        lista.append(f(f"FIL-PLI-{largo}-{'BB' if formato == 'Big Blue' else 'ST'}",
                       f"Cartucho plisado lavable {largo} pulg {formato}", cat, "PuraGota",
                       (190 + 10 * largo) * (1.9 if formato == "Big Blue" else 1),
                       f"Cartucho plisado de poliéster de {largo} pulgadas, lavable y reutilizable.",
                       {"Material": "Poliéster plisado", "Retención": "20 micras", "Tamaño": f"{largo} pulg",
                        "Formato": formato}, "filtro", ("sedimentos",), f"Plisado {largo} pulg"))
    fam.append(lista)
    lista = []
    for tipo in ["estándar", "con cabezal"]:
        lista.append(f(f"FIL-REG-{'CB' if tipo == 'con cabezal' else 'ST'}", f"Filtro para regadera {tipo}", cat,
                       "PuraGota", 420 if tipo == "estándar" else 690,
                       f"Filtro para regadera {tipo} con carbón y KDF que reduce cloro en el agua de baño.",
                       {"Material": "Carbón activado y KDF", "Conexión": "1/2 pulg"}, "filtro", ("carbon",),
                       f"Regadera {tipo}"))
    for tipo in ["10 pulg", "en línea"]:
        lista.append(f(f"FIL-REM-{'10' if tipo == '10 pulg' else 'LN'}", f"Cartucho remineralizador {tipo}", cat,
                       "PuraGota", 310 if tipo == "10 pulg" else 260,
                       f"Postfiltro remineralizador {tipo} que añade calcio y magnesio al agua de ósmosis.",
                       {"Material": "Minerales calcíticos", "Formato": tipo}, "filtro", ("carbon",),
                       f"Remineralizador {tipo}"))
    fam.append(lista)
    return fam


# ----------------------------------------------------------------------- accesorios
def _accesorios(f):
    cat = "Accesorios hidráulicos"
    fam = []

    def item(sku, nombre, valor, descripcion, specs, figura, rotulo, marca="Selloflex"):
        return f(sku, nombre, cat, marca, valor, descripcion, specs, "accesorio", (figura,), rotulo)

    fam.append([item(f"ACC-FLO-{D[m][1]}-{'LT' if mat == 'latón' else 'PL'}", f"Válvula de llenado con flotador {mat} {m} pulg",
                     (160 if mat == "latón" else 95) * (1 + D[m][2]),
                     f"Válvula de llenado con flotador de {mat} de {m} pulgadas para tinacos y cisternas.",
                     {"Conexión": f"{m} pulg", "Material": mat.capitalize() if mat != "plástico" else "Polipropileno",
                      "Uso": "Tinaco y cisterna"}, "flotador", f"Flotador {m} {mat}")
                for m, mat in combinar(["1/2", "3/4", "1"], ["latón", "plástico"]) if (m, mat) != ("1/2", "plástico")])
    fam.append([item(f"ACC-NIV-{m:02d}", f"Interruptor de nivel (electronivel) cable {m} m", 230 + 12 * m,
                     f"Interruptor de nivel con cable de {m} m que arranca y apaga la bomba según el nivel del tinaco.",
                     {"Material": "Polipropileno", "Cable": f"{m} m", "Voltaje": "127/220 V"}, "flotador", f"Nivel {m} m")
                for m in [3, 5, 10, 15]])
    fam.append([item(f"ACC-TEF-{D[a][1]}-{largo}-{'P10' if p == 10 else 'R1'}",
                     f"Cinta teflón {a} pulg x {largo} m" + (" (paquete de 10)" if p == 10 else ""),
                     (6 + 0.9 * largo) * (1 + D[a][2] * 0.5) * p * (0.85 if p == 10 else 1),
                     f"Cinta de PTFE de {a} pulgada y {largo} m para sellar roscas de agua.",
                     {"Ancho": f"{a} pulg", "Largo": f"{largo} m por rollo", "Material": "PTFE", "Piezas": str(p)},
                     "teflon", f"Teflón {a} x {largo} m")
                for (a, largo), p in combinar([("1/2", 10), ("3/4", 15), ("1", 25)], [1, 10])])
    fam.append([item(f"ACC-CEM-{ml:04d}-{'AP' if ap else 'RG'}",
                     f"Cemento para PVC {ml} ml" + (" alta presión" if ap else " regular"),
                     (0.42 * ml + 40) * (1.2 if ap else 1),
                     f"Cemento solvente para PVC en lata de {ml} ml" + (", fórmula de alta presión." if ap else "."),
                     {"Contenido": f"{ml} ml", "Material": "Solvente para PVC", "Uso": "PVC hidráulico y sanitario"},
                     "cemento", f"Cemento {ml} ml")
                for ml, ap in combinar([125, 250, 500, 1000], [False, True]) if not (ml == 250 and not ap)])
    fam.append([item(f"ACC-LIM-{ml}", f"Limpiador primer para PVC {ml} ml", 0.32 * ml + 35,
                     f"Limpiador para preparar tubo y conexión de PVC antes del cementado, {ml} ml.",
                     {"Contenido": f"{ml} ml", "Material": "Solvente limpiador"}, "cemento", f"Primer {ml} ml")
                for ml in [250, 500]])
    lista = []
    for cm, (con, cod) in combinar([30, 40, 50, 60, 80], [("1/2 x 1/2", "LV"), ("1/2 x 7/8", "WC")]):
        if cm == 40 and cod == "LV":
            continue
        lista.append(item(f"ACC-FLX-{cm}-{cod}", f"Manguera flexible {'lavabo' if cod == 'LV' else 'WC'} {con} pulg, {cm} cm",
                          60 + 1.0 * cm + (15 if cod == "WC" else 0),
                          f"Manguera de acero inoxidable trenzado de {cm} cm para {'lavabo' if cod == 'LV' else 'WC'}.",
                          {"Largo": f"{cm} cm", "Conexión": f"{con} pulg", "Material": "Acero inoxidable trenzado"},
                          "flexible", f"{cm} cm {'lavabo' if cod == 'LV' else 'WC'}"))
    fam.append(lista)
    fam.append([item(f"ACC-MUL-{D[m][1]}-{'JA' if jarro else 'SJ'}",
                     f"Multiconector para tinaco {m} pulg" + (" con jarro de aire" if jarro else " sin jarro"),
                     (320 + (60 if jarro else 0)) * (1 + 0.3 * D[m][2]),
                     f"Multiconector de salida de {m} pulgada con válvula de esfera" + (" y jarro de aire." if jarro else "."),
                     {"Salida": f"{m} pulg", "Material": "Polipropileno", "Jarro de aire": "Sí" if jarro else "No"},
                     "multiconector", f"Multiconector {m}")
                for m, jarro in combinar(["3/4", "1"], [True, False]) if not (m == "3/4" and jarro)])
    fam.append([item(f"ACC-JAR-{D[m][1]}", f"Jarro de aire {m} pulg", 120 * (1 + D[m][2]),
                     f"Jarro de aire de {m} pulgada para la bajada del tinaco: evita bolsas de aire en la línea.",
                     {"Conexión": f"{m} pulg", "Material": "PVC"}, "multiconector", f"Jarro {m}") for m in ["3/4", "1"]])
    fam.append([item(f"ACC-ABR-{D[m][1]}", f"Abrazaderas para tubo {m} pulg (paquete de 10)", 45 + 40 * D[m][2],
                     f"Paquete de 10 abrazaderas tipo uña de {m} pulgada para fijar tubería a muro.",
                     {"Diámetro": f"{m} pulg", "Material": "Acero galvanizado", "Piezas": "10"}, "flexible",
                     f"Abrazadera {m}") for m in ["1/2", "3/4", "1", "1-1/4", "1-1/2", "2"]])
    fam.append([item(f"ACC-MAN-{p:03d}", f"Manómetro 0–{p} psi conexión 1/4 pulg", 150 + 0.6 * p,
                     f"Manómetro de carátula de 0 a {p} psi con conexión inferior de 1/4 pulgada.",
                     {"Rango": f"0–{p} psi", "Conexión": "1/4 pulg", "Material": "Acero y latón"}, "flotador",
                     f"0–{p} psi") for p in [60, 100, 160, 300]])
    fam.append([item(f"ACC-TUE-{D[m][1]}", f"Tuerca para tinaco {m} pulg", 55 + 45 * D[m][2],
                     f"Conector de pared (tuerca y contratuerca) de {m} pulgadas para salidas de tinaco o cisterna.",
                     {"Diámetro": f"{m} pulg", "Material": "Polipropileno", "Empaque": "EPDM"}, "multiconector",
                     f"Tuerca {m}") for m in ["3/4", "1", "1-1/4", "1-1/2", "2"]])
    fam.append([item(f"ACC-HER-{n:02d}", f"Llave para tubo {n} pulg", 120 + 30 * n,
                     f"Llave para tubo (stillson) de {n} pulgadas para apretar conexiones roscadas.",
                     {"Largo": f"{n} pulg", "Material": "Acero forjado"}, "flexible", f"Llave {n} pulg", "Craftcito Pro")
                for n in [10, 14, 18, 24]])
    fam.append([item(f"ACC-COR-{c}", f"Cortatubo para {mat}", v, f"Herramienta de corte limpio para tubo de {mat}.",
                     {"Capacidad": mat, "Material": "Acero y aluminio"}, "flexible", f"Cortatubo {c}", "Craftcito Pro")
                for c, mat, v in [("PV114", "PVC hasta 1-1/4 pulg", 220), ("PV212", "PVC hasta 2-1/2 pulg", 390),
                                  ("CU", "cobre hasta 1-1/8 pulg", 260)]])
    fam.append([item(f"ACC-TFU-{w}", f"Termofusora para PPR {w} W", 1300 + 0.9 * w,
                     f"Termofusora de {w} W con dados de 20 a 63 mm para unir tubería y conexiones de PPR.",
                     {"Potencia": f"{w} W", "Material": "Aluminio con teflón", "Voltaje": "127 V"}, "flexible",
                     f"Termofusora {w} W", "Craftcito Pro") for w in [800, 1500]])
    fam.append([item(f"ACC-SEL-{ml:03d}", f"Sellador líquido para roscas {ml} ml", 70 + 0.9 * ml,
                     f"Sellador anaeróbico para roscas metálicas, {ml} ml.", {"Contenido": f"{ml} ml",
                     "Material": "Sellador anaeróbico"}, "cemento", f"Sellador {ml} ml") for ml in [50, 100, 250]])
    fam.append([item(f"ACC-BAS-{largo:04d}", f"Base metálica para tinaco hasta {largo:,} L", 900 + 0.6 * largo,
                     f"Base de ángulo de acero con pintura anticorrosiva para tinacos de hasta {largo:,} litros.",
                     {"Capacidad": f"Hasta {largo:,} L", "Material": "Acero con pintura epóxica"}, "multiconector",
                     f"Base {largo:,} L") for largo in [1100, 2500]])
    fam.append([item(f"ACC-TAP-{p}", f"Tapa de repuesto {p} pulg para tinaco o cisterna", 140 + 9 * p,
                     f"Tapa roscada de repuesto de {p} pulgadas.", {"Diámetro": f"{p} pulg", "Material": "Polietileno"},
                     "multiconector", f"Tapa {p} pulg") for p in [18, 24]])
    fam.append([item(f"ACC-COL-{m.replace('x', 'X')}-{mat[:2].upper()}", f"Coladera de piso {m} cm {mat}",
                     (110 if mat == "PVC" else 210) * (1 if m == "10x10" else 1.4),
                     f"Coladera de piso de {m} cm en {mat} con trampa de olores.",
                     {"Medida": f"{m} cm", "Material": mat.capitalize() if mat != "PVC" else "PVC"}, "multiconector",
                     f"Coladera {m} {mat}") for m, mat in combinar(["10x10", "15x15"], ["PVC", "acero inoxidable"])])
    fam.append([item(f"ACC-HWC-{c}", f"{n}", v, d, {"Material": "Plástico ABS y hule", "Conexión": "1/2 pulg", "Uso": "WC"},
                     "flotador", r)
                for c, n, v, d, r in [("CMP", "Kit de herrajes completo para WC", 289,
                                       "Válvula de admisión y de descarga con sapo para tanque de WC.", "Herrajes WC"),
                                      ("ADM", "Válvula de admisión para WC", 149,
                                       "Válvula de llenado ajustable para tanque de WC.", "Admisión WC"),
                                      ("DES", "Válvula de descarga para WC", 159,
                                       "Válvula de descarga con sapo de repuesto para tanque de WC.", "Descarga WC")]])
    fam.append([item(f"ACC-AIS-{D[m][1]}", f"Aislante térmico para tubo {m} pulg, 1.8 m", 38 + 28 * D[m][2],
                     f"Coquilla de espuma de 1.8 m para tubo de {m} pulgada: reduce pérdidas de calor y condensación.",
                     {"Diámetro": f"{m} pulg", "Material": "Espuma de polietileno", "Largo": "1.8 m"}, "flexible",
                     f"Aislante {m}") for m in ["1/2", "3/4", "1"]])
    fam.append([item(f"ACC-MED-{D[m][1]}", f"Medidor de agua volumétrico {m} pulg", 690 + 400 * D[m][2],
                     f"Medidor volumétrico de {m} pulgada para registrar consumo (uso demostrativo).",
                     {"Diámetro": f"{m} pulg", "Material": "Latón"}, "multiconector", f"Medidor {m}")
                for m in ["1/2", "3/4"]])
    fam.append([item(f"ACC-MJA-{largo:02d}-{d.replace('/', '')}", f"Manguera para jardín {d} pulg, {largo} m", 8 * largo * (1.25 if d == "5/8" else 1) + 60,
                     f"Manguera reforzada para jardín de {d} pulgada y {largo} m con conectores.",
                     {"Diámetro": f"{d} pulg", "Largo": f"{largo} m", "Material": "PVC reforzado"}, "flexible",
                     f"Jardín {largo} m {d}") for largo, d in combinar([15, 25, 30], ["1/2", "5/8"])])
    fam.append([item(f"ACC-CMJ-{D[m][1]}", f"Kit de conectores rápidos para manguera {m} pulg", 90 + 60 * D[m][2],
                     f"Conectores rápidos para manguera de {m} pulgada: llave, manguera y accesorios.",
                     {"Diámetro": f"{m} pulg", "Material": "Plástico ABS", "Piezas": "4"}, "multiconector",
                     f"Conectores {m}") for m in ["1/2", "3/4"]])
    fam.append([item(f"ACC-ASP-{c}", f"Aspersor de jardín {t}", v, f"Aspersor {t} para riego de jardín.",
                     {"Tipo": t.capitalize(), "Material": "Plástico ABS y latón", "Conexión": "1/2 pulg para manguera"},
                     "flexible", f"Aspersor {t}")
                for c, t, v in [("ROT", "rotativo", 189), ("IMP", "de impacto", 249), ("OSC", "oscilante", 219)]])
    fam.append([item(f"ACC-TRI-{s}", f"Temporizador de riego {s} salida{'s' if s > 1 else ''}", 480 + 260 * s,
                     f"Programador de riego de {s} salida{'s' if s > 1 else ''} para llave de jardín.",
                     {"Salidas": str(s), "Material": "Plástico ABS", "Alimentación": "Baterías AA"}, "multiconector",
                     f"Riego {s} salidas") for s in [1, 2]])
    fam.append([item("ACC-DET-WC", "Tabletas detectoras de fugas para WC (paquete de 6)", 69,
                     "Tabletas de colorante que revelan fugas en el tanque del WC.",
                     {"Material": "Colorante alimentario", "Piezas": "6"}, "cemento", "Detector de fugas")])
    return fam


# ------------------------------------------------------------------------------ kits
def _kits(f):
    cat = "Kits de instalación"
    fam = []

    def kit(sku, nombre, valor, descripcion, specs, contenido, rotulo):
        return f(sku, nombre, cat, "Craftcito Pro", valor, descripcion, specs, "kit", (tuple(contenido),), rotulo)

    lista = []
    for rango, nivel in combinar([("hasta 1,100 L", "1100", 3 / 4), ("1,100 a 2,500 L", "2500", 1),
                                  ("2,500 a 5,000 L", "5000", 1.25)], ["básico", "completo", "premium"]):
        texto, cod, diam = rango
        if cod == "2500" and nivel == "básico":
            continue
        piezas = {"básico": 8, "completo": 12, "premium": 15}[nivel]
        lista.append(kit(f"KIT-TIN-{cod}-{nivel[:2].upper()}", f"Kit {nivel} para tinaco {texto}",
                         (520 + 130 * piezas) * (1 + 0.25 * diam),
                         f"Kit {nivel} para instalar tinacos de {texto}: multiconector, flotador, tuercas unión y "
                         "sellos." + (" Incluye filtro de entrada." if nivel != "básico" else "")
                         + (" Válvula de llenado de alto flujo." if nivel == "premium" else ""),
                         {"Piezas": str(piezas), "Compatible": f"Tinacos de {texto}", "Material": "PVC y polipropileno"},
                         ["flotador", "union", "teflon"], f"Tinaco {nivel}"))
    fam.append(lista)
    lista = []
    for nivel, medida in combinar(["básico", "con electronivel", "completo"], ["1", "1-1/4"]):
        if nivel == "con electronivel" and medida == "1":
            continue
        piezas = {"básico": 5, "con electronivel": 6, "completo": 9}[nivel]
        lista.append(kit(f"KIT-CIS-{nivel[:3].upper()}-{D[medida][1]}", f"Kit de cisterna {nivel} {medida} pulg",
                         (800 + 150 * piezas) * (1.15 if medida != "1" else 1),
                         f"Kit {nivel} para equipar cisternas con salida de {medida} pulgada.",
                         {"Piezas": str(piezas), "Diámetro": f"{medida} pulg", "Material": "PVC y latón"},
                         ["pichancha", "nivel", "teflon"], f"Cisterna {nivel}"))
    fam.append(lista)
    lista = []
    for medida, nivel in combinar(["1", "1-1/4"], ["básico", "con manómetro y tanque"]):
        if medida == "1" and nivel == "con manómetro y tanque":
            continue
        lista.append(kit(f"KIT-PRE-{D[medida][1]}-{'MT' if 'tanque' in nivel else 'BA'}",
                         f"Kit de conexión para presurizador {medida} pulg {nivel}",
                         (780 + (900 if "tanque" in nivel else 0)) * (1.15 if medida != "1" else 1),
                         f"Kit {nivel} para instalar un presurizador con tubería de {medida} pulgada.",
                         {"Diámetro": f"{medida} pulg", "Material": "Latón y PVC",
                          "Incluye": "Manómetro y tanque de 2 L" if "tanque" in nivel else "Válvulas y tuercas unión"},
                         ["valvula", "manometro"], f"Presurizador {medida}"))
    fam.append(lista)
    lista = []
    for hp, tipo in combinar(["1/2", "1", "2"], ["periférica", "centrífuga"]):
        lista.append(kit(f"KIT-BOM-{hp.replace('/', '')}-{tipo[:3].upper()}", f"Kit de succión y descarga para bomba {tipo} {hp} HP",
                         650 + 520 * float(Fraction(hp)) + (180 if tipo == "centrífuga" else 0),
                         f"Válvula de pie, check, tuercas unión y conexiones para instalar una bomba {tipo} de {hp} HP.",
                         {"Compatible": f"Bomba {tipo} {hp} HP", "Material": "PVC y latón", "Piezas": "9"},
                         ["pichancha", "valvula", "union"], f"Bomba {hp} HP {tipo[:4]}."))
    fam.append(lista)
    fam.append([kit(f"KIT-BAN-{m}", f"Kit de conexiones para baño completo en {m}", v,
                    f"Conexiones para lavabo, WC y regadera en {m}: codos, tees, llaves angulares y flexibles.",
                    {"Material": m, "Piezas": "28"}, ["union", "valvula", "teflon"], f"Baño {m}")
                for m, v in [("PVC", 890), ("CPVC", 1190), ("PPR", 1390)]])
    fam.append([kit(f"KIT-CAL-{ {'de gas': 'GAS', 'eléctrico': 'ELE', 'solar': 'SOL'}[t]}-{m.replace('/', '')}", f"Kit de conexión para calentador {t} {m} pulg",
                    (420 if t != "solar" else 980) * (1 + 0.4 * D[m][2]),
                    f"Flexibles, válvula de alivio y conexiones para instalar un calentador {t} con tubería de {m} pulgada.",
                    {"Tipo": t.capitalize(), "Diámetro": f"{m} pulg", "Material": "Acero inoxidable y latón"},
                    ["valvula", "union"], f"Calentador {t}")
                for t, m in combinar(["de gas", "eléctrico", "solar"], ["1/2", "3/4"])])
    fam.append([kit(f"KIT-GOT-{m:03d}", f"Kit de riego por goteo para {m} m²", 380 + 9.5 * m,
                    f"Manguera, goteros, conectores y filtro para regar por goteo un área de {m} m².",
                    {"Superficie": f"{m} m²", "Material": "Polietileno", "Incluye": "Filtro de malla"},
                    ["union", "teflon"], f"Goteo {m} m²") for m in [10, 25, 50, 100]])
    fam.append([kit(f"KIT-PLU-{c:05d}", f"Kit de captación pluvial para tanque de {c:,} L", 900 + 0.22 * c,
                    f"Bajante, filtro de hojas, separador de primeras lluvias y rebosadero para tanques de {c:,} L.",
                    {"Compatible": f"Tanques de {c:,} L", "Material": "PVC", "Entrada": "4 pulg"},
                    ["union", "valvula"], f"Pluvial {c:,} L") for c in [1000, 2500, 5000]])
    fam.append([kit(f"KIT-REP-{m[:3].upper()}", f"Kit de reparación de fugas para tubería de {m}", v,
                    f"Abrazaderas de reparación, cinta y sellador para fugas en tubería de {m}.",
                    {"Material": m.capitalize() if m != "PVC" else "PVC", "Piezas": "6"}, ["teflon", "union"],
                    f"Reparación {m}") for m, v in [("PVC", 249), ("cobre", 389), ("galvanizado", 339)]])
    fam.append([kit(f"KIT-FBT-{e}", f"Kit de instalación de filtro bajo tarja {e} etapa{'s' if e > 1 else ''}", 300 + 160 * e,
                    f"Conectores, llave de cuello de ganso y manguera para instalar un filtro de {e} etapa"
                    f"{'s' if e > 1 else ''} bajo la tarja.", {"Etapas": str(e), "Material": "Polietileno y latón"},
                    ["valvula", "union"], f"Bajo tarja {e} etapas") for e in [1, 2, 3]])
    fam.append([kit(f"KIT-TFU-{r}", f"Kit de termofusión PPR {r.replace('-', ' a ')} mm", v,
                    f"Termofusora, dados de {r.replace('-', ' a ')} mm, cortatubo y conexiones básicas de PPR.",
                    {"Diámetros": f"{r.replace('-', ' a ')} mm", "Material": "PPR y aluminio"},
                    ["union", "teflon"], f"Termofusión {r}") for r, v in [("20-32", 1690), ("20-63", 2390)]])
    fam.append([kit("KIT-MTO-TIN", "Kit de mantenimiento y limpieza de tinaco", 459,
                    "Cepillo, cloro granulado, guantes y bitácora para la limpieza semestral del tinaco.",
                    {"Piezas": "5", "Material": "Varios", "Uso": "Limpieza semestral"}, ["flotador", "teflon"],
                    "Limpieza tinaco")])
    return fam


GENERADORES = {
    "Tinacos": _tinacos, "Cisternas": _cisternas, "Bombas de agua": _bombas,
    "Presurizadores": _presurizadores, "Tuberías PVC y CPVC": _tuberias,
    "Conexiones hidráulicas": _conexiones, "Válvulas y llaves de paso": _valvulas,
    "Filtros de agua": _filtros, "Accesorios hidráulicos": _accesorios, "Kits de instalación": _kits,
}


def generar_variantes(clase, base) -> tuple:
    """952 variantes: lo necesario por categoría para llegar al objetivo con los curados."""
    fabrica = _Fabrica(clase, base)
    por_categoria = {c: sum(1 for p in base if p.categoria == c) for c in OBJETIVO}
    nuevos = []
    for categoria, generador in GENERADORES.items():
        faltan = OBJETIVO[categoria] - por_categoria[categoria]
        nuevos.extend(_repartir(generador(fabrica), faltan))
    return tuple(nuevos)

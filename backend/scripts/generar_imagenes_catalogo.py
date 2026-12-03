"""Genera una ilustración SVG original por SKU del catálogo de demostración.

  python -m scripts.generar_imagenes_catalogo   (desde backend/)

Cada imagen se dibuja según el tipo de producto (tinaco, bomba, válvula, ...) y lleva su
medida o capacidad, así que no hay dos iguales. Son ilustraciones propias, no fotos de
fabricantes: no hay derechos de terceros ni marcas reales.
"""
from __future__ import annotations

import sys
from pathlib import Path

from xml.sax.saxutils import escape

from app.catalogo_demo import PRODUCTOS, ProductoDemo

DESTINO = Path(__file__).resolve().parents[2] / "mobile" / "craftcito_app" / "assets" / "productos"

INK = "#0B2E3A"
TEAL = "#00A99D"
TEAL_DARK = "#007C80"
MINT = "#C9F7EE"
CORAL = "#FF7A59"
SUN = "#FFB547"
BRASS = "#C9A04A"
BRASS_DARK = "#8F6B22"
STEEL = "#A9BCC0"
STEEL_DARK = "#6E8890"
PVC = "#F4F7F7"
CPVC = "#EBDDBA"

FONDOS = {
    "Tinacos": ("#E3F6F3", "#C9EDE6"),
    "Cisternas": ("#E6F0F5", "#CFE2EA"),
    "Bombas de agua": ("#EAF3F1", "#D3E6E2"),
    "Presurizadores": ("#E8F0FA", "#D2E0F2"),
    "Tuberías PVC y CPVC": ("#F3F6F1", "#E2EBDF"),
    "Conexiones hidráulicas": ("#F5F1EA", "#E9DFCF"),
    "Válvulas y llaves de paso": ("#F7EFE6", "#EBDCC9"),
    "Filtros de agua": ("#E5F5F7", "#CBEAEF"),
    "Accesorios hidráulicos": ("#EEF2EF", "#DCE5DF"),
    "Kits de instalación": ("#FFF5E6", "#F7E2C3"),
}


def rect(x, y, w, h, fill, rx=6, extra=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{rx}" fill="{fill}" {extra}/>'


def ellipse(cx, cy, rx, ry, fill, extra=""):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="{fill}" {extra}/>'


def circle(cx, cy, r, fill, extra=""):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" {extra}/>'


def line(x1, y1, x2, y2, stroke, w=3, extra=""):
    return (f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{stroke}" '
            f'stroke-width="{w}" stroke-linecap="round" {extra}/>')


def path(d, fill="none", stroke=None, w=0, extra=""):
    trazo = f' stroke="{stroke}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
    return f'<path d="{d}" fill="{fill}"{trazo} {extra}/>'


def etiqueta(texto: str, x=200, y=262) -> str:
    ancho = 22 + len(texto) * 9.2
    return (rect(x - ancho / 2, y - 17, ancho, 30, INK, 15)
            + f'<text x="{x}" y="{y + 4}" text-anchor="middle" font-family="sans-serif" '
              f'font-size="15" font-weight="700" fill="#FFFFFF">{texto}</text>')


def sombra(cx=200, cy=236, rx=110):
    return ellipse(cx, cy, rx, 11, "#0B2E3A", 'opacity="0.13"')


# ------------------------------------------------------------------ dibujos
def tinaco(cap: str, cuerpo: str, alto: float, ancho: float, equipado=False) -> str:
    x, base = 200 - ancho / 2, 232
    y = base - alto
    s = [sombra(rx=ancho * 0.62)]
    s.append(rect(x, y, ancho, alto, cuerpo, 18))
    for i in range(1, 5):  # nervaduras
        yy = y + alto * i / 5
        s.append(line(x + 6, yy, x + ancho - 6, yy, "#FFFFFF", 2, 'opacity="0.18"'))
    s.append(rect(x + 12, y + 10, 10, alto - 22, "#FFFFFF", 5, 'opacity="0.22"'))
    s.append(ellipse(200, y + 2, ancho / 2, 16, cuerpo))
    s.append(ellipse(200, y, ancho / 2 - 8, 11, "#FFFFFF", 'opacity="0.16"'))
    s.append(rect(178, y - 18, 44, 16, INK, 5))
    s.append(rect(184, y - 22, 32, 6, STEEL_DARK, 3))
    if equipado:
        s.append(rect(x + ancho - 4, base - 40, 38, 10, "#E9EEF0", 4))
        s.append(circle(x + ancho + 30, base - 35, 9, CORAL))
        s.append(rect(x - 34, y + 22, 38, 9, "#E9EEF0", 4))
    return "".join(s)


def cisterna(cap: str, ancho: float, alto: float, horizontal=False) -> str:
    s = [rect(30, 120, 340, 118, "#B89B74", 8), rect(30, 112, 340, 12, "#7FA45A", 6)]
    for i in range(9):  # textura de tierra
        s.append(circle(52 + i * 38, 160 + (i % 3) * 22, 3, "#9C805D"))
    x = 200 - ancho / 2
    y = 225 - alto
    s.append(rect(x, y, ancho, alto, "#2F5E8C", 40 if horizontal else 24))
    for i in range(1, 4 if horizontal else 5):
        if horizontal:
            xx = x + ancho * i / 4
            s.append(line(xx, y + 8, xx, y + alto - 8, "#FFFFFF", 3, 'opacity="0.2"'))
        else:
            yy = y + alto * i / 5
            s.append(line(x + 8, yy, x + ancho - 8, yy, "#FFFFFF", 3, 'opacity="0.2"'))
    tapas = [170, 230] if horizontal else [200]
    for cx in tapas:
        s.append(rect(cx - 22, y - 26, 44, 30, "#3D72A3", 6))
        s.append(rect(cx - 28, 104, 56, 12, INK, 4))
    s.append(path(f"M{x + 18} {y + alto - 22} q 30 -10 60 0 t 60 0", stroke="#9FD0F5", w=3))
    return "".join(s)


def bomba(tipo: str, potencia: str) -> str:
    s = [sombra()]
    if tipo in ("periferica", "periferica_grande", "centrifuga"):
        grande = tipo != "periferica"
        s.append(rect(70, 210, 260, 18, INK, 6))
        s.append(rect(150, 120, 150, 92, "#2F6D73" if tipo != "centrifuga" else "#1F5A87", 22))
        for i in range(7):
            s.append(rect(166 + i * 18, 124, 7, 84, "#FFFFFF", 3, 'opacity="0.18"'))
        r = 58 if grande else 48
        s.append(circle(140, 165, r, "#2B4C57"))
        s.append(circle(140, 165, r - 12, STEEL))
        s.append(circle(140, 165, r - 30, STEEL_DARK))
        s.append(circle(140, 165, 8, "#FFFFFF"))
        s.append(rect(120, 165 - r - 22, 40, 26, STEEL_DARK, 4))
        s.append(rect(70, 155, 30, 22, STEEL_DARK, 4))
        if tipo == "centrifuga":
            s.append(path("M95 120 q 45 -45 95 -5", stroke="#1F5A87", w=14))
        s.append(rect(230, 96, 52, 28, INK, 6))
    elif tipo == "sumergible":
        s.append(rect(165, 50, 70, 180, "#C9D5D8", 30))
        s.append(rect(175, 60, 14, 160, "#FFFFFF", 7, 'opacity="0.6"'))
        for i in range(5):
            s.append(rect(170, 150 + i * 14, 60, 5, STEEL_DARK, 2))
        s.append(rect(185, 30, 30, 24, STEEL_DARK, 5))
        s.append(path("M235 70 C 290 60 300 130 330 120", stroke=INK, w=5))
        s.append(ellipse(320, 165, 16, 22, SUN))
        s.append(path("M330 120 L320 145", stroke=INK, w=3))
    else:  # pozo
        s.append(rect(185, 18, 30, 222, "#C9D5D8", 14))
        s.append(rect(191, 24, 6, 210, "#FFFFFF", 3, 'opacity="0.7"'))
        for i in range(12):
            s.append(line(186, 40 + i * 9, 214, 40 + i * 9, STEEL_DARK, 2))
        s.append(rect(183, 160, 34, 70, "#7D9AA1", 12))
        s.append(path("M215 40 C 270 50 260 120 300 110", stroke=INK, w=4))
        s.append(rect(60, 30, 60, 200, "#B89B74", 10, 'opacity="0.35"'))
        s.append(rect(280, 30, 60, 200, "#B89B74", 10, 'opacity="0.35"'))
    return "".join(s)


def presurizador(tipo: str) -> str:
    s = [sombra()]
    if tipo == "tanque24":
        s.append(ellipse(270, 150, 62, 70, "#2D74C4"))
        s.append(ellipse(250, 125, 18, 26, "#FFFFFF", 'opacity="0.25"'))
        s.append(rect(240, 210, 60, 18, INK, 5))
        s.append(rect(60, 205, 170, 16, INK, 5))
        s.append(rect(110, 140, 110, 66, "#2F6D73", 18))
        s.append(circle(105, 172, 36, "#2B4C57"))
        s.append(circle(105, 172, 22, STEEL))
        s.append(circle(160, 112, 18, "#FFFFFF", f'stroke="{INK}" stroke-width="4"'))
        s.append(line(160, 112, 170, 102, CORAL, 3))
    elif tipo == "variable":
        s.append(rect(70, 210, 260, 18, INK, 6))
        s.append(rect(150, 128, 150, 84, "#2F6D73", 20))
        s.append(circle(140, 170, 50, "#2B4C57"))
        s.append(circle(140, 170, 34, STEEL))
        s.append(rect(205, 56, 110, 78, INK, 10))
        s.append(rect(216, 66, 88, 36, "#3BE0C2", 5))
        s.append('<text x="260" y="92" text-anchor="middle" font-family="sans-serif" font-size="20" '
                 'font-weight="700" fill="#0B2E3A">42 psi</text>')
        for i in range(3):
            s.append(circle(230 + i * 30, 118, 6, [CORAL, SUN, TEAL][i]))
    elif tipo == "control":
        s.append(rect(130, 60, 140, 160, "#F2F5F6", 16, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(circle(200, 112, 34, "#FFFFFF", f'stroke="{INK}" stroke-width="5"'))
        for i in range(-3, 4):
            s.append(line(200 + 26 * (i / 3.5), 90, 200 + 22 * (i / 3.5), 96, INK, 2))
        s.append(line(200, 112, 218, 96, CORAL, 4))
        s.append(rect(160, 160, 80, 24, INK, 5))
        s.append(circle(175, 172, 5, "#3BE0C2"))
        s.append(circle(195, 172, 5, SUN))
        s.append(rect(185, 220, 30, 18, BRASS, 4))
        s.append(rect(185, 38, 30, 24, BRASS, 4))
    else:  # hidroneumático 50 L
        s.append(rect(140, 40, 120, 180, "#2D74C4", 56))
        s.append(rect(156, 70, 16, 120, "#FFFFFF", 8, 'opacity="0.25"'))
        s.append(rect(150, 214, 100, 18, INK, 5))
        s.append(rect(260, 190, 50, 14, BRASS, 4))
        s.append(circle(330, 180, 22, "#FFFFFF", f'stroke="{INK}" stroke-width="4"'))
        s.append(line(330, 180, 340, 168, CORAL, 3))
        s.append(rect(188, 26, 24, 18, BRASS, 4))
    return "".join(s)


def tubo(color: str, grosor: float, largo_txt: str, sanitario=False) -> str:
    s = [sombra(rx=150)]
    g = grosor
    s.append('<g transform="rotate(-18 200 150)">')
    s.append(rect(40, 150 - g / 2, 300, g, color, g / 2, f'stroke="{STEEL_DARK}" stroke-width="2"'))
    s.append(rect(50, 150 - g / 2 + 4, 280, g / 5, "#FFFFFF", g / 10, 'opacity="0.7"'))
    s.append(ellipse(340, 150, g / 4 + 4, g / 2, color, f'stroke="{STEEL_DARK}" stroke-width="2"'))
    s.append(ellipse(340, 150, g / 4 - 2, g / 2 - 7, "#5D7680"))
    if sanitario:
        s.append(rect(30, 150 - g / 2 - 6, 30, g + 12, color, 8, f'stroke="{STEEL_DARK}" stroke-width="2"'))
    s.append(f'<text x="170" y="{150 + 5}" text-anchor="middle" font-family="sans-serif" font-size="12" '
             f'font-weight="700" fill="{TEAL_DARK}">{largo_txt}</text>')
    s.append("</g>")
    return "".join(s)


def conexion(tipo: str, color: str, piezas: str | None) -> str:
    s = [sombra(rx=90)]
    borde = f'stroke="{STEEL_DARK}" stroke-width="3"'
    if tipo == "codo":
        s.append(path("M110 200 L110 140 Q110 90 160 90 L250 90", stroke=color, w=46))
        s.append(path("M110 200 L110 140 Q110 90 160 90 L250 90", stroke="#FFFFFF", w=8, extra='opacity="0.5"'))
        s.append(rect(84, 188, 52, 30, color, 6, borde))
        s.append(rect(238, 64, 30, 52, color, 6, borde))
    elif tipo == "tee":
        s.append(rect(70, 112, 260, 50, color, 10, borde))
        s.append(rect(175, 150, 50, 80, color, 8, borde))
        for x in (70, 300):
            s.append(rect(x, 104, 30, 66, color, 6, borde))
        s.append(rect(167, 205, 66, 30, color, 6, borde))
    elif tipo == "union":
        s.append(rect(60, 125, 280, 40, color, 10, borde))
        s.append(path("M150 105 L250 105 L265 145 L250 185 L150 185 L135 145 Z", fill=color, stroke=STEEL_DARK, w=3))
        for x in (165, 185, 205, 225):
            s.append(line(x, 110, x, 180, STEEL_DARK, 2))
    elif tipo == "codo45":
        s.append(path("M100 210 L180 130 L290 130", stroke=color, w=46))
        s.append(path("M100 210 L180 130 L290 130", stroke="#FFFFFF", w=8, extra='opacity="0.5"'))
        s.append(rect(270, 104, 30, 52, color, 6, borde))
        s.append(path("M70 200 L110 240 L130 220 L90 180 Z", fill=color, stroke=STEEL_DARK, w=3))
    elif tipo == "cople":
        s.append(rect(110, 115, 180, 64, color, 12, borde))
        s.append(line(200, 112, 200, 182, STEEL_DARK, 3))
        s.append(rect(122, 124, 156, 10, "#FFFFFF", 5, 'opacity="0.5"'))
    elif tipo == "tapon":
        s.append(rect(140, 105, 110, 84, color, 14, borde))
        s.append(ellipse(250, 147, 18, 42, color, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(150, 114, 86, 10, "#FFFFFF", 5, 'opacity="0.5"'))
    elif tipo == "cruz":
        s.append(rect(70, 122, 260, 46, color, 10, borde))
        s.append(rect(177, 50, 46, 190, color, 10, borde))
        for x, y, w, h in ((62, 114, 26, 62), (312, 114, 26, 62), (169, 42, 62, 26), (169, 222, 62, 26)):
            s.append(rect(x, y, w, h, color, 6, borde))
    elif tipo == "reduccion":
        s.append(rect(90, 108, 120, 78, color, 10, borde))
        s.append(rect(205, 124, 110, 46, color, 8, borde))
        s.append(path("M210 108 L235 124 L235 170 L210 186 Z", fill=color, stroke=STEEL_DARK, w=3))
    elif tipo == "adaptador_hembra":
        s.append(rect(80, 115, 110, 60, color, 10, borde))
        s.append(path("M190 104 L245 104 L262 145 L245 186 L190 186 Z", fill=color, stroke=STEEL_DARK, w=3))
        s.append(ellipse(262, 145, 10, 30, "#5D7680"))
    else:  # adaptador macho
        s.append(rect(80, 115, 110, 60, color, 10, borde))
        s.append(path("M190 108 L230 108 L245 145 L230 182 L190 182 Z", fill=color, stroke=STEEL_DARK, w=3))
        s.append(rect(245, 125, 80, 40, color, 6, borde))
        for x in range(252, 325, 9):
            s.append(line(x, 125, x - 5, 165, STEEL_DARK, 2))
    if piezas:
        s.append(rect(300, 30, 64, 40, CORAL, 20))
        s.append(f'<text x="332" y="57" text-anchor="middle" font-family="sans-serif" font-size="18" '
                 f'font-weight="800" fill="#FFFFFF">x{piezas}</text>')
    return "".join(s)


def valvula(tipo: str) -> str:
    s = [sombra(rx=100)]
    if tipo in ("esfera_pvc", "esfera_laton"):
        cuerpo = PVC if tipo == "esfera_pvc" else BRASS
        s.append(rect(60, 135, 280, 46, cuerpo, 10, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(ellipse(200, 158, 62, 52, cuerpo, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(ellipse(185, 140, 20, 14, "#FFFFFF", 'opacity="0.5"'))
        s.append(rect(192, 82, 16, 30, STEEL_DARK, 4))
        s.append(rect(120, 70, 170, 22, CORAL if tipo == "esfera_laton" else "#2D74C4", 11))
        if tipo == "esfera_laton":
            for x in (60, 310):
                s.append(path(f"M{x} 128 l15 0 l0 60 l-15 0 z", fill=BRASS_DARK))
    elif tipo == "check":
        s.append(rect(60, 130, 280, 56, BRASS, 10, f'stroke="{BRASS_DARK}" stroke-width="3"'))
        s.append(path("M130 130 Q200 60 270 130 Z", fill=BRASS, stroke=BRASS_DARK, w=3))
        s.append(rect(178, 80, 44, 22, BRASS_DARK, 6))
        s.append(path("M140 158 L250 158 M230 144 L252 158 L230 172", stroke="#FFFFFF", w=6))
    elif tipo == "angular":
        s.append(rect(150, 150, 120, 36, "#D7DEE1", 12, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(150, 150, 36, 90, "#D7DEE1", 12, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(158, 158, 10, 70, "#FFFFFF", 5))
        s.append(rect(262, 140, 70, 56, "#E8EEF0", 28, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(circle(297, 168, 12, STEEL))
        s.append(rect(120, 150, 34, 36, BRASS, 6))
    else:  # compuerta
        s.append(rect(60, 160, 280, 46, BRASS, 10, f'stroke="{BRASS_DARK}" stroke-width="3"'))
        s.append(rect(160, 110, 80, 70, BRASS, 12, f'stroke="{BRASS_DARK}" stroke-width="3"'))
        s.append(rect(193, 64, 14, 50, STEEL_DARK, 4))
        s.append(ellipse(200, 62, 70, 16, CORAL))
        s.append(ellipse(200, 62, 46, 8, "#FFFFFF", 'opacity="0.35"'))
        for a in (-50, 0, 50):
            s.append(line(200, 62, 200 + a, 62, "#B5452E", 4))
    return "".join(s)


def filtro(tipo: str) -> str:
    s = [sombra(rx=100)]
    if tipo == "sedimentos":
        s.append(rect(120, 40, 160, 34, "#2D74C4", 8))
        s.append(rect(90, 46, 34, 22, BRASS, 4))
        s.append(rect(276, 46, 34, 22, BRASS, 4))
        s.append(rect(145, 74, 110, 158, "#D8F1F6", 22, 'opacity="0.85" stroke="#7FB8C4" stroke-width="3"'))
        s.append(rect(170, 88, 60, 130, "#F2E6C9", 12))
        for i in range(8):
            s.append(line(172, 100 + i * 15, 228, 100 + i * 15, "#D9C79A", 3))
    elif tipo == "carbon":
        s.append(rect(150, 40, 100, 190, "#2E3437", 16))
        for i in range(10):
            s.append(line(154, 58 + i * 17, 246, 58 + i * 17, "#4A5357", 4))
        s.append(rect(140, 32, 120, 18, "#1E64AE", 6))
        s.append(rect(140, 222, 120, 18, "#1E64AE", 6))
        s.append(circle(200, 41, 7, "#FFFFFF"))
    elif tipo == "entrada":
        s.append(rect(120, 110, 160, 70, "#CFE6EC", 30, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        for x in range(135, 270, 10):
            s.append(line(x, 118, x, 172, STEEL, 2))
        for y in range(124, 172, 10):
            s.append(line(128, y, 272, y, STEEL, 1.5))
        s.append(rect(60, 128, 64, 34, PVC, 8, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(276, 128, 64, 34, PVC, 8, f'stroke="{STEEL_DARK}" stroke-width="3"'))
    else:  # ósmosis
        for i, x in enumerate((70, 125, 180)):
            s.append(rect(x, 80, 46, 140, ["#DFF3F7", "#2E3437", "#F2E6C9"][i], 12,
                          'stroke="#7FB8C4" stroke-width="2"'))
        s.append(rect(62, 66, 172, 18, INK, 5))
        s.append(rect(250, 150, 80, 80, "#2D74C4", 36))
        s.append(path("M300 150 L300 70 Q300 40 330 40 L345 40 L345 60", stroke="#C9D5D8", w=8))
        s.append(rect(286, 140, 28, 12, STEEL_DARK, 3))
    return "".join(s)


def accesorio(tipo: str) -> str:
    s = [sombra(rx=100)]
    if tipo == "flotador":
        s.append(circle(270, 150, 50, "#F5F7F8", f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(ellipse(255, 132, 16, 10, "#FFFFFF"))
        s.append(line(130, 120, 222, 148, STEEL_DARK, 8))
        s.append(rect(70, 100, 70, 40, BRASS, 8))
        s.append(rect(46, 108, 30, 24, BRASS_DARK, 4))
    elif tipo == "teflon":
        for i, cx in enumerate((130, 200, 270)):
            s.append(circle(cx, 150 + (i % 2) * 14, 44, "#FFFFFF", f'stroke="{STEEL}" stroke-width="3"'))
            s.append(circle(cx, 150 + (i % 2) * 14, 20, "#D9E3E6"))
    elif tipo == "cemento":
        s.append(rect(140, 70, 120, 160, "#2D74C4", 12))
        s.append(rect(140, 120, 120, 64, "#FFFFFF"))
        s.append('<text x="200" y="158" text-anchor="middle" font-family="sans-serif" font-size="20" '
                 'font-weight="800" fill="#0B2E3A">PVC</text>')
        s.append(rect(160, 48, 80, 26, "#1B4E86", 6))
        s.append(rect(220, 30, 12, 50, "#7A5A28", 4))
    elif tipo == "flexible":
        s.append(path("M80 190 C 120 60 260 60 300 170", stroke=STEEL_DARK, w=22))
        s.append(path("M80 190 C 120 60 260 60 300 170", stroke="#D7DEE1", w=14,
                      extra='stroke-dasharray="6 5"'))
        s.append(rect(55, 180, 50, 34, "#D7DEE1", 6, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(278, 160, 50, 34, "#D7DEE1", 6, f'stroke="{STEEL_DARK}" stroke-width="3"'))
    else:  # multiconector
        s.append(rect(80, 130, 240, 40, "#F0F3F4", 10, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(170, 70, 40, 64, "#F0F3F4", 8, f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(150, 56, 80, 18, "#2D74C4", 9))
        s.append(ellipse(270, 150, 30, 30, "#F0F3F4", f'stroke="{STEEL_DARK}" stroke-width="3"'))
        s.append(rect(250, 110, 40, 18, CORAL, 9))
        s.append(rect(60, 136, 26, 28, BRASS, 4))
    return "".join(s)


def kit(contenido: list[str]) -> str:
    s = [sombra(rx=130)]
    s.append(path("M70 120 L200 90 L330 120 L330 225 L70 225 Z", fill="#D9A15B"))
    s.append(path("M70 120 L200 150 L330 120", stroke="#B9813C", w=3))
    s.append(path("M70 120 L40 80 L170 52 L200 90 Z", fill="#E8B676"))
    s.append(path("M330 120 L360 80 L230 52 L200 90 Z", fill="#E8B676"))
    s.append(rect(150, 168, 100, 34, "#FFFFFF", 6))
    s.append('<text x="200" y="191" text-anchor="middle" font-family="sans-serif" font-size="16" '
             'font-weight="800" fill="#0B2E3A">KIT</text>')
    iconos = {
        "flotador": circle(120, 70, 22, "#F5F7F8", f'stroke="{STEEL_DARK}" stroke-width="3"'),
        "teflon": circle(280, 64, 20, "#FFFFFF", f'stroke="{STEEL}" stroke-width="3"') + circle(280, 64, 8, "#D9E3E6"),
        "valvula": rect(185, 40, 40, 30, BRASS, 6) + rect(170, 30, 70, 10, CORAL, 5),
        "manometro": circle(280, 62, 22, "#FFFFFF", f'stroke="{INK}" stroke-width="4"') + line(280, 62, 290, 52, CORAL, 3),
        "pichancha": rect(108, 50, 28, 40, STEEL, 6) + line(112, 60, 132, 60, STEEL_DARK, 2) + line(112, 72, 132, 72, STEEL_DARK, 2),
        "nivel": ellipse(200, 52, 16, 22, SUN) + path("M200 30 C 210 10 240 20 245 5", stroke=INK, w=3),
        "union": rect(180, 40, 44, 34, PVC, 6, f'stroke="{STEEL_DARK}" stroke-width="3"'),
    }
    for nombre in contenido:
        s.append(iconos[nombre])
    return "".join(s)


def dibujo(p: ProductoDemo) -> tuple[str, str]:
    """Devuelve (figura SVG, texto de la etiqueta)."""
    sku, specs = p.sku, p.especificaciones
    if p.categoria == "Tinacos":
        litros = int(specs["Capacidad"].replace(",", "").split()[0])
        alto = 95 + min(litros, 5000) ** 0.5 * 1.55
        ancho = 95 + min(litros, 5000) ** 0.5 * 1.6
        color = "#1F2A2E" if "bicapa" in specs["Material"].lower() else (
            "#3C6E8F" if "tricapa" in specs["Material"].lower() else "#5A6B70")
        if sku == "TIN-750":
            color = "#2B3A3F"
        return tinaco(specs["Capacidad"], color, alto, min(ancho, 230), equipado="equipado" in p.nombre), specs["Capacidad"]
    if p.categoria == "Cisternas":
        litros = int(specs["Capacidad"].replace(",", "").split()[0])
        horizontal = "horizontal" in p.nombre
        ancho = 250 if horizontal else 90 + litros ** 0.5 * 1.3
        alto = 80 if horizontal else 60 + litros ** 0.5 * 0.6
        return cisterna(specs["Capacidad"], ancho, min(alto, 105), horizontal), specs["Capacidad"]
    if p.categoria == "Bombas de agua":
        tipo = {"BOM-05": "periferica", "BOM-075P": "periferica_grande", "BOM-1C": "centrifuga",
                "BOM-SUM05": "sumergible", "BOM-POZO1": "pozo"}[sku]
        return bomba(tipo, specs["Potencia"]), f'{specs["Potencia"]} · {specs["Tipo"].split()[0]}'
    if p.categoria == "Presurizadores":
        tipo = {"PRE-24": "tanque24", "PRE-VV1": "variable", "PRE-CTL": "control", "PRE-HN50": "hidro"}[sku]
        texto = {"PRE-24": "1/2 HP · 24 L", "PRE-VV1": "1 HP · variable", "PRE-CTL": "Control 1 pulg",
                 "PRE-HN50": "Tanque 50 L"}[sku]
        return presurizador(tipo), texto
    if p.categoria == "Tuberías PVC y CPVC":
        diametro = specs["Diámetro"]
        grosor = {"1/2 pulg": 26, "3/4 pulg": 34, "1 pulg": 42, "4 pulg": 76}[diametro]
        color = CPVC if "CPVC" in p.nombre else PVC
        material = "CPVC" if "CPVC" in p.nombre else ("PVC sanitario" if "sanitario" in p.nombre else "PVC")
        return tubo(color, grosor, f'{material} {specs["Largo"]}', "sanitario" in p.nombre), f"{material} {diametro}"
    if p.categoria == "Conexiones hidráulicas":
        tipo = {"CON-CD12": "codo", "CON-TE34": "tee", "CON-TU1": "union", "CON-CP12": "codo",
                "CON-AM34": "adaptador"}[sku]
        color = CPVC if specs.get("Material") == "CPVC" else PVC
        return conexion(tipo, color, specs.get("Piezas")), f'{specs.get("Material", "PVC")} {specs["Diámetro"]}'
    if p.categoria == "Válvulas y llaves de paso":
        tipo = {"VAL-ES12": "esfera_pvc", "VAL-ES1L": "esfera_laton", "VAL-CH1": "check",
                "VAL-AN12": "angular", "VAL-CO34": "compuerta"}[sku]
        medida = specs.get("Diámetro") or f'{specs["Entrada"]} x 3/8'
        return valvula(tipo), medida
    if p.categoria == "Filtros de agua":
        tipo = {"FIL-SED10": "sedimentos", "FIL-CAR10": "carbon", "FIL-ENT": "entrada", "FIL-RO5": "osmosis"}[sku]
        texto = {"FIL-SED10": "5 micras · 10 pulg", "FIL-CAR10": "Carbón 10 pulg", "FIL-ENT": "Malla lavable",
                 "FIL-RO5": "5 etapas"}[sku]
        return filtro(tipo), texto
    if p.categoria == "Accesorios hidráulicos":
        tipo = {"ACC-001": "flotador", "ACC-TEF": "teflon", "ACC-CEM": "cemento", "ACC-FLX40": "flexible",
                "ACC-MULTI": "multiconector"}[sku]
        texto = {"ACC-001": "Flotador 1/2 pulg", "ACC-TEF": "3 rollos · 10 m", "ACC-CEM": "250 ml",
                 "ACC-FLX40": "40 cm · 1/2 pulg", "ACC-MULTI": "Salida 3/4 pulg"}[sku]
        return accesorio(tipo), texto
    contenido = {"KIT-TIN": ["flotador", "union", "teflon"], "KIT-CIS": ["pichancha", "nivel", "teflon"],
                 "KIT-PRE": ["valvula", "manometro"]}[sku]
    return kit(contenido), f'{specs["Piezas"]} piezas'


FIGURAS = {"tinaco": tinaco, "cisterna": cisterna, "bomba": bomba, "presurizador": presurizador,
           "tubo": tubo, "conexion": conexion, "valvula": valvula, "filtro": filtro,
           "accesorio": accesorio, "kit": lambda contenido: kit(list(contenido))}


def codigo(sku: str) -> str:
    """SKU discreto en la esquina: distingue variantes que comparten silueta."""
    return (f'<text x="388" y="22" text-anchor="end" font-family="sans-serif" font-size="11" '
            f'font-weight="700" fill="{INK}" opacity="0.55">{sku}</text>')


def svg(p: ProductoDemo) -> str:
    claro, oscuro = FONDOS[p.categoria]
    if p.figura:
        figura, texto = FIGURAS[p.figura](*p.figura_args), p.rotulo
        figura += codigo(p.sku)
    else:
        figura, texto = dibujo(p)
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 300" width="400" height="300">'
        f'<title>{escape(p.nombre)}</title>'
        '<defs><linearGradient id="f" x1="0" y1="0" x2="1" y2="1">'
        f'<stop offset="0" stop-color="{claro}"/><stop offset="1" stop-color="{oscuro}"/>'
        '</linearGradient></defs>'
        '<rect width="400" height="300" fill="url(#f)"/>'
        + circle(352, 40, 70, "#FFFFFF", 'opacity="0.22"')
        + circle(40, 270, 60, "#FFFFFF", 'opacity="0.18"')
        + figura + etiqueta(escape(texto)) + "</svg>\n"
    )


def main() -> int:
    DESTINO.mkdir(parents=True, exist_ok=True)
    contenidos = {}
    for p in PRODUCTOS:
        contenido = svg(p)
        contenidos[p.sku] = contenido
        (DESTINO / Path(p.imagen).name).write_text(contenido, encoding="utf-8", newline="\n")
    validos = {Path(p.imagen).name for p in PRODUCTOS}
    for archivo in DESTINO.glob("*.svg"):
        if archivo.name not in validos:
            archivo.unlink()
    repetidas = len(contenidos) - len(set(contenidos.values()))
    print(f"{len(contenidos)} ilustraciones en {DESTINO} ({repetidas} repetidas)")
    return 1 if repetidas else 0


if __name__ == "__main__":
    sys.exit(main())

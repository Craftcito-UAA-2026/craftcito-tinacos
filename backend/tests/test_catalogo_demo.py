"""Catálogo de demostración (1,000 productos): fichas, SKU, imágenes e inventario por zona."""
import re
from collections import Counter
from decimal import Decimal
from pathlib import Path

from app.catalogo_demo import CATEGORIAS, PRODUCTOS, PRODUCTOS_CURADOS, SKU_ORIGINALES
from app.catalogo_variantes import OBJETIVO, existencias

ASSETS = Path(__file__).resolve().parents[2] / "mobile" / "craftcito_app" / "assets" / "productos"
NUEVOS = [p for p in PRODUCTOS if p.sku not in SKU_ORIGINALES]
VARIANTES = PRODUCTOS[len(PRODUCTOS_CURADOS):]
# Los 48 SKU que ya estaban en producción antes de la ampliación.
SKU_ANTERIORES = {p.sku for p in PRODUCTOS_CURADOS}
MEDIDAS = {"Capacidad", "Diámetro", "Potencia", "Presión de trabajo", "Presión máxima", "Tanque", "Largo",
           "Contenido", "Ancho", "Tamaño", "Rango", "Medida", "Superficie", "Compatible", "Entrada",
           "Conexión", "Salida", "Etapas", "Caudal", "Volumen de resina", "Diámetros", "Cable", "Piezas",
           "Producción", "Retención", "Módulos", "Precarga", "Presión de arranque", "Salidas", "Formato"}


def test_exactamente_1000_productos_en_las_10_categorias():
    assert len(PRODUCTOS) == 1000
    assert len(VARIANTES) == 952
    assert len(CATEGORIAS) == 10
    por_categoria = Counter(p.categoria for p in PRODUCTOS)
    assert por_categoria == OBJETIVO
    # Las familias con más variantes comerciales concentran más productos.
    assert por_categoria["Conexiones hidráulicas"] > por_categoria["Tinacos"]
    assert por_categoria["Tuberías PVC y CPVC"] > por_categoria["Presurizadores"]


def test_conserva_los_48_sku_anteriores():
    assert len(SKU_ANTERIORES) == 48
    assert SKU_ANTERIORES <= {p.sku for p in PRODUCTOS}
    assert SKU_ORIGINALES <= SKU_ANTERIORES
    # Ninguna variante reutiliza un SKU curado.
    assert not SKU_ANTERIORES & {p.sku for p in VARIANTES}


def test_sku_y_nombres_unicos_y_descriptivos():
    skus = [p.sku for p in PRODUCTOS]
    assert len(skus) == len(set(skus))
    assert all(re.fullmatch(r"[A-Z]{3}(-[A-Z0-9]+)+", s) for s in skus)
    nombres = [p.nombre.lower() for p in PRODUCTOS]
    assert len(nombres) == len(set(nombres))
    # Sin nombres genéricos tipo "Producto 001" o "Tinaco 002".
    assert not [n for n in nombres if re.fullmatch(r"(producto|tinaco|bomba|válvula|art[ií]culo) ?\d+", n)]


def test_ficha_completa_material_y_medida():
    for p in PRODUCTOS:
        assert p.nombre.strip() and p.marca.strip(), p.sku
        assert len(p.descripcion) >= 60, p.sku
        assert len(p.especificaciones) >= 3, p.sku
        assert "Material" in p.especificaciones, p.sku
        assert set(p.especificaciones) & MEDIDAS, f"{p.sku} sin capacidad, diámetro, potencia o presión"
        assert all(v.strip() for v in p.especificaciones.values()), p.sku


def test_precios_positivos_en_centavos_y_coherentes():
    for p in PRODUCTOS:
        assert Decimal("19") <= p.precio <= Decimal("150000"), p.sku
        assert p.precio == p.precio.quantize(Decimal("0.01"))
    tinacos = {p.especificaciones["Capacidad"]: p.precio for p in VARIANTES if p.sku.startswith("TIN-BIC-")
               and p.sku.endswith("-NG")}
    assert tinacos["1,500 L"] < tinacos["2,500 L"] < tinacos["3,000 L"], "El precio debe crecer con la capacidad"
    bombas = [p for p in VARIANTES if p.sku.startswith("BOM-CEN-") and p.sku.endswith("-220-HI")]
    por_hp = sorted(bombas, key=lambda p: p.precio)
    assert [p.especificaciones["Potencia"] for p in por_hp][-1] == "3 HP"


def test_no_menciona_certificaciones_oficiales():
    texto = " ".join(p.descripcion + " ".join(p.especificaciones.values()) for p in PRODUCTOS).lower()
    for palabra in ("nom-", "certificad", "iso 9001", "nsf", "ul listed"):
        assert palabra not in texto


def test_imagen_propia_valida_por_producto():
    rutas = [p.imagen for p in PRODUCTOS]
    assert len(rutas) == len(set(rutas))
    contenidos = set()
    for p in PRODUCTOS:
        # Mismo patrón que el CHECK productos_imagen_asset de la base.
        assert re.fullmatch(r"assets/productos/[a-z0-9-]+\.svg", p.imagen)
        archivo = ASSETS / Path(p.imagen).name
        assert archivo.is_file(), f"Falta la ilustración de {p.sku}"
        texto = archivo.read_text(encoding="utf-8")
        assert texto.startswith("<svg") and texto.rstrip().endswith("</svg>")
        assert len(texto.encode()) < 8_000, f"Ilustración demasiado pesada: {p.sku}"
        contenidos.add(texto)
    assert len(contenidos) == len(PRODUCTOS), "Hay ilustraciones repetidas"
    # No quedan ilustraciones huérfanas de SKU que no existen.
    assert {a.name for a in ASSETS.glob("*.svg")} == {Path(r).name for r in rutas}


def test_existencias_no_negativas_y_por_zona():
    for i, zona in enumerate(("norte", "centro", "sur")):
        valores = [p.existencias[i] for p in PRODUCTOS]
        assert min(valores) >= 0
        assert any(v == 0 for v in valores), f"{zona} sin agotados"
        assert any(1 <= v <= 5 for v in valores), f"{zona} sin pocas unidades"
        assert any(6 <= v <= 20 for v in valores), f"{zona} sin disponibilidad normal"
        assert any(v > 20 for v in valores), f"{zona} sin existencias abundantes"
    distintas = sum(1 for p in VARIANTES if len(set(p.existencias)) > 1)
    assert distintas / len(VARIANTES) > 0.9, "Las existencias deben ser independientes por zona"
    assert NUEVOS[0].existencias_en("sur") == NUEVOS[0].existencias[2]


def test_existencias_reproducibles():
    assert existencias("TIN-BIC-00450-AR") == existencias("TIN-BIC-00450-AR")
    assert existencias("TIN-BIC-00450-AR") != existencias("TIN-BIC-00600-AR")


def test_especificaciones_con_acentos_y_en_orden():
    ro = next(p for p in PRODUCTOS if p.sku == "FIL-RO5")
    assert ro.especificaciones_json()[0] == ["Etapas", "5"]
    pozo = next(p for p in PRODUCTOS if p.sku == "BOM-POZO1")
    assert "Altura máxima" in pozo.especificaciones and "Diámetro" in pozo.especificaciones
    claves = {k for p in PRODUCTOS for k in p.especificaciones}
    assert not claves & {"Presion de trabajo", "Diametro", "Cedula", "Tamano", "Instalacion"}

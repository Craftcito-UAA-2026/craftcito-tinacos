"""Catálogo de demostración: datos completos, SKU únicos, imágenes e inventario por zona."""
import re
from collections import Counter
from pathlib import Path

from app.catalogo_demo import CATEGORIAS, PRODUCTOS, SKU_ORIGINALES

ASSETS = Path(__file__).resolve().parents[2] / "mobile" / "craftcito_app" / "assets" / "productos"
NUEVOS = [p for p in PRODUCTOS if p.sku not in SKU_ORIGINALES]


def test_al_menos_40_productos_nuevos_en_las_10_categorias():
    assert len(NUEVOS) >= 40
    assert len(CATEGORIAS) == 10
    por_categoria = Counter(p.categoria for p in PRODUCTOS)
    assert set(por_categoria) == set(CATEGORIAS)
    assert min(por_categoria.values()) >= 3


def test_sku_unicos_y_no_duplica_la_semilla():
    skus = [p.sku for p in PRODUCTOS]
    assert len(skus) == len(set(skus))
    assert all(re.fullmatch(r"[A-Z]{3}-[A-Z0-9]+", s) for s in skus)
    # Los 4 originales se completan, no se vuelven a crear con otro SKU.
    assert SKU_ORIGINALES <= set(skus)
    nombres = [p.nombre.lower() for p in PRODUCTOS]
    assert len(nombres) == len(set(nombres))


def test_ficha_completa_y_precios_razonables():
    for p in PRODUCTOS:
        assert p.nombre.strip() and p.marca.strip()
        assert len(p.descripcion) >= 60, p.sku
        assert len(p.especificaciones) >= 3, p.sku
        assert 30 <= p.precio <= 40000, p.sku
        assert p.precio == p.precio.quantize(p.precio.__class__("0.01"))


def test_imagen_propia_por_producto():
    rutas = [p.imagen for p in PRODUCTOS]
    assert len(rutas) == len(set(rutas))
    contenidos = set()
    for p in PRODUCTOS:
        assert re.fullmatch(r"assets/productos/[a-z0-9-]+\.svg", p.imagen)
        archivo = ASSETS / Path(p.imagen).name
        assert archivo.is_file(), f"Falta la ilustración de {p.sku}"
        texto = archivo.read_text(encoding="utf-8")
        assert texto.startswith("<svg") and p.nombre in texto
        contenidos.add(texto)
    assert len(contenidos) == len(PRODUCTOS), "Hay ilustraciones repetidas"


def test_existencias_distintas_por_zona_con_abundantes_pocas_y_agotadas():
    for i, zona in enumerate(("norte", "centro", "sur")):
        valores = [p.existencias[i] for p in NUEVOS]
        assert any(v == 0 for v in valores), f"{zona} sin agotados"
        assert any(1 <= v <= 5 for v in valores), f"{zona} sin pocas unidades"
        assert any(v > 20 for v in valores), f"{zona} sin existencias abundantes"
    assert all(len(set(p.existencias)) > 1 for p in NUEVOS)
    assert NUEVOS[0].existencias_en("sur") == NUEVOS[0].existencias[2]


def test_especificaciones_con_acentos_y_en_orden():
    ro = next(p for p in PRODUCTOS if p.sku == "FIL-RO5")
    assert ro.especificaciones_json()[0] == ["Etapas", "5"]
    pozo = next(p for p in PRODUCTOS if p.sku == "BOM-POZO1")
    assert "Altura máxima" in pozo.especificaciones and "Diámetro" in pozo.especificaciones
    claves = {k for p in PRODUCTOS for k in p.especificaciones}
    assert not claves & {"Presion de trabajo", "Diametro", "Cedula", "Tamano", "Instalacion"}

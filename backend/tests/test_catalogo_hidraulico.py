"""Pruebas del catálogo hidráulico sintético sin conexión a PostgreSQL."""
from scripts.ampliar_catalogo import catalogo_hidraulico


def test_cantidad_y_categorias():
    productos = catalogo_hidraulico()
    assert len(productos) == 715
    assert len({p.categoria for p in productos}) == 22


def test_sku_unico_y_datos_validos():
    productos = catalogo_hidraulico()
    assert len({p.sku for p in productos}) == len(productos)
    assert all(p.sku.startswith("HID-") for p in productos)
    assert all(p.nombre.strip() for p in productos)
    assert all(p.precio > 0 for p in productos)
    assert all(p.stock_inicial >= 0 for p in productos)


def test_catalogo_reproducible_y_sin_colision_con_demo():
    primero = catalogo_hidraulico()
    segundo = catalogo_hidraulico()
    assert primero == segundo
    assert not {"TIN-1100", "TIN-750", "BOM-05", "ACC-001"}.intersection(
        {p.sku for p in primero}
    )

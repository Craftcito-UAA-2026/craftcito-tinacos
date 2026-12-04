"""Reglas de precio y promociones (sin base de datos)."""
from datetime import datetime, timedelta, timezone
from decimal import Decimal

import pytest

from app.precios import (
    PrecioInvalidoError, Promocion, cotizar_linea, dinero, mejor_promocion, precio_con_descuento,
    redondear, totales, validar_porcentaje,
)

AHORA = datetime(2026, 12, 2, 18, 0, tzinfo=timezone.utc)
DIA = timedelta(days=1)


def promo(codigo="bombas-10", pct="10", categoria="Bombas de agua", sku=None, inicio=None, fin=None,
          activa=True):
    return Promocion(codigo=codigo, nombre=codigo, porcentaje=Decimal(pct),
                     inicio=inicio or AHORA - DIA, fin=fin or AHORA + DIA, activa=activa,
                     categoria=None if sku else categoria, sku=sku)


def test_diez_por_ciento_con_redondeo_comercial():
    assert precio_con_descuento(Decimal("1599.00"), Decimal("10")) == Decimal("1439.10")
    # 0.5 centavos se redondea hacia arriba (ROUND_HALF_UP), no al par.
    assert precio_con_descuento(Decimal("0.25"), Decimal("10")) == Decimal("0.23")
    assert precio_con_descuento(Decimal("33.35"), Decimal("10")) == Decimal("30.02")
    assert redondear(Decimal("2.675")) == Decimal("2.68")
    assert precio_con_descuento(Decimal("100.00"), None) == Decimal("100.00")


def test_importes_exactos_por_linea_y_totales():
    linea = cotizar_linea(1, "BOM-05", "Bomba", "Bombas de agua", None, Decimal("1599.00"), 3, 10, promo())
    assert linea.precio_unitario == Decimal("1439.10")
    assert linea.importe == Decimal("4317.30")
    assert linea.ahorro == Decimal("479.70")
    otra = cotizar_linea(2, "TIN-450", "Tinaco", "Tinacos", None, Decimal("1649.00"), 1, 5, None)
    t = totales([linea, otra])
    assert (t.subtotal, t.descuento, t.envio, t.total) == (
        Decimal("6446.00"), Decimal("479.70"), Decimal("0.00"), Decimal("5966.30"))
    assert dinero(t.total) == "5966.30"


@pytest.mark.parametrize("pct", ["0", "-5", "90.01", "100", "12.345", "NaN", "Infinity"])
def test_porcentajes_invalidos(pct):
    with pytest.raises(PrecioInvalidoError):
        validar_porcentaje(Decimal(pct))


def test_porcentaje_debe_ser_decimal():
    with pytest.raises(PrecioInvalidoError):
        validar_porcentaje(10.0)  # type: ignore[arg-type]


def test_nunca_negativo_y_rechaza_precios_invalidos():
    assert precio_con_descuento(Decimal("0.01"), Decimal("90")) >= Decimal("0.00")
    for malo in (Decimal("-1"), Decimal("NaN")):
        with pytest.raises(PrecioInvalidoError):
            precio_con_descuento(malo, None)
    with pytest.raises(PrecioInvalidoError):
        cotizar_linea(1, "X", "X", "Tinacos", None, Decimal("10"), 0, 5, None)
    with pytest.raises(PrecioInvalidoError):
        totales([])


def test_solo_promociones_activas_y_vigentes():
    assert mejor_promocion([promo()], "BOM-05", "Bombas de agua", AHORA).codigo == "bombas-10"
    assert mejor_promocion([promo(activa=False)], "BOM-05", "Bombas de agua", AHORA) is None
    vencida = promo(inicio=AHORA - 10 * DIA, fin=AHORA - DIA)
    futura = promo(inicio=AHORA + DIA, fin=AHORA + 5 * DIA)
    assert mejor_promocion([vencida, futura], "BOM-05", "Bombas de agua", AHORA) is None
    # El fin es exclusivo: en el instante final ya no aplica.
    assert mejor_promocion([promo(fin=AHORA)], "BOM-05", "Bombas de agua", AHORA) is None
    # Productos fuera de la promoción no reciben descuento.
    assert mejor_promocion([promo()], "TIN-450", "Tinacos", AHORA) is None


def test_no_se_acumulan_gana_la_mayor_y_desempata_por_codigo():
    categoria = promo(codigo="bombas-10", pct="10")
    producto = promo(codigo="bom05-15", pct="15", sku="BOM-05")
    elegida = mejor_promocion([categoria, producto], "BOM-05", "Bombas de agua", AHORA)
    assert elegida.codigo == "bom05-15"
    linea = cotizar_linea(1, "BOM-05", "Bomba", "Bombas de agua", None, Decimal("1599.00"), 1, 5, elegida)
    assert linea.precio_unitario == Decimal("1359.15")  # 15 %, no 25 % ni 10 % + 15 %
    empate = [promo(codigo="b-diez", pct="10"), promo(codigo="a-diez", pct="10")]
    assert mejor_promocion(empate, "BOM-05", "Bombas de agua", AHORA).codigo == "a-diez"


def test_promocion_mal_definida():
    with pytest.raises(PrecioInvalidoError):
        Promocion("x-1", "x", Decimal("10"), AHORA, AHORA + DIA, categoria="Tinacos", sku="TIN-450")
    with pytest.raises(PrecioInvalidoError):
        Promocion("x-1", "x", Decimal("10"), AHORA, AHORA - DIA, categoria="Tinacos")

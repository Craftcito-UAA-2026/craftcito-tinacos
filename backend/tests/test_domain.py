from decimal import Decimal
import pytest
from app.domain import (
    Accesorio, PedidoInvalidoError, StockInsuficienteError, Tinaco,
    calcular_total, simular_compra,
)

def test_total():
    assert calcular_total([(Decimal("299.50"), 2)]) == Decimal("599.00")

def test_sin_carrito():
    with pytest.raises(PedidoInvalidoError):
        calcular_total([])

def test_stock_cero():
    assert simular_compra(1, 1) == 0

def test_ultimo_tinaco_no_se_vende_dos_veces():
    disponible = simular_compra(1, 1)
    with pytest.raises(StockInsuficienteError):
        simular_compra(disponible, 1)

def test_polimorfismo():
    articulos = [Tinaco("TIN-1", "Tinaco", Decimal("200"), 1100),
                 Accesorio("ACC-1", "Flotador", Decimal("20"), "Válvula")]
    assert "1100 L" in articulos[0].etiqueta()
    assert "Válvula" in articulos[1].etiqueta()

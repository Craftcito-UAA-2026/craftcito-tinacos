"""Proceso de análisis: limpieza, indicadores, conclusión y gráficas (sin BD)."""
import json
from datetime import datetime, timezone
from decimal import Decimal

import pandas as pd

from scripts import analyze_system as analisis


def _ventas() -> pd.DataFrame:
    fila = lambda zona, prod, cant, estado, mes: {  # noqa: E731
        "zona": zona, "producto": prod, "cantidad": cant, "precio_unitario": Decimal("100.00"),
        "creado_en": datetime(2026, mes, 3, tzinfo=timezone.utc), "estado": estado}
    return pd.DataFrame([
        fila("centro", "Tinaco 1100 L", 3, "entregado", 1),
        fila("centro", "Tinaco 1100 L", 2, "confirmado", 2),
        fila("sur", "Bomba", 1, "confirmado", 2),
        fila("norte", "Bomba", 9, "cancelado", 2),
        fila("norte", "Flotador", 0, "confirmado", 2),
    ])


def _stock() -> pd.DataFrame:
    return pd.DataFrame([{"zona": "centro", "producto": "Bomba", "existencias": 2},
                         {"zona": "sur", "producto": "Tinaco 1100 L", "existencias": 40}])


def test_limpieza_excluye_cancelados_y_cantidades_invalidas():
    limpio = analisis.limpiar(_ventas())
    assert len(limpio) == 3
    assert set(limpio["mes"]) == {"2026-01", "2026-02"}
    assert limpio["importe"].sum() == 600.0


def test_indicadores_y_conclusion_con_cifras():
    datos = analisis.indicadores(analisis.limpiar(_ventas()), _stock())
    assert datos["top_productos"] == {"Tinaco 1100 L": 5, "Bomba": 1}
    assert datos["ventas_por_zona"] == {"centro": 500.0, "sur": 100.0}
    assert datos["productos_en_escasez"] == 1
    texto = analisis.conclusion(datos)
    assert "Zona con mayor venta: centro" in texto and "Tinaco 1100 L" in texto


def test_sin_ventas_no_inventa_conclusiones():
    vacio = analisis.limpiar(pd.DataFrame(columns=["zona", "producto", "cantidad",
                                                   "precio_unitario", "creado_en", "estado"]))
    datos = analisis.indicadores(vacio, pd.DataFrame(columns=["zona", "producto", "existencias"]))
    assert datos["lineas_vendidas"] == 0
    assert "no es posible concluir" in analisis.conclusion(datos)


def test_reporte_genera_tres_graficas_y_resumen(tmp_path, monkeypatch):
    monkeypatch.setattr(analisis, "get_data", lambda: (_ventas(), _stock()))
    resumen = analisis.report(tmp_path)
    for nombre in ("ventas_por_producto.png", "ventas_por_zona.png", "ventas_por_mes.png"):
        assert (tmp_path / nombre).stat().st_size > 0
    guardado = json.loads((tmp_path / "resumen.json").read_text(encoding="utf-8"))
    assert guardado["importe_total"] == resumen["importe_total"] == 600.0

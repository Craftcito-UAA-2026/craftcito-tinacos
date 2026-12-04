"""Proceso de análisis: limpieza, indicadores, conclusión y gráficas (sin BD)."""
import json
from datetime import datetime, timedelta, timezone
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


def _entregas() -> pd.DataFrame:
    base = datetime(2026, 2, 3, 10, tzinfo=timezone.utc)
    return pd.DataFrame([
        {"zona": "centro", "creado_en": base, "entregado_en": base + timedelta(minutes=30)},
        {"zona": "centro", "creado_en": base, "entregado_en": base + timedelta(minutes=50)},
        {"zona": "sur", "creado_en": base, "entregado_en": base + timedelta(minutes=120)},
        # Dato inválido (entrega antes de la compra): se descarta en la limpieza.
        {"zona": "sur", "creado_en": base, "entregado_en": base - timedelta(minutes=5)},
    ])


def test_tiempo_medio_de_entrega_por_zona():
    tiempos = analisis.minutos_entrega(_entregas())
    assert tiempos.to_dict() == {"centro": 40.0, "sur": 120.0}
    assert analisis.minutos_entrega(pd.DataFrame()).empty
    datos = analisis.indicadores(analisis.limpiar(_ventas()), _stock(), _entregas())
    texto = analisis.conclusion(datos)
    assert "más lento en sur (120 min)" in texto and "más rápido en centro (40 min)" in texto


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


def test_reporte_genera_cuatro_graficas_y_resumen(tmp_path, monkeypatch):
    monkeypatch.setattr(analisis, "get_data", lambda: (_ventas(), _stock(), _entregas()))
    resumen = analisis.report(tmp_path)
    for nombre in ("ventas_por_producto.png", "ventas_por_zona.png", "ventas_por_mes.png",
                   "tiempo_entrega_por_zona.png"):
        assert (tmp_path / nombre).stat().st_size > 0
    guardado = json.loads((tmp_path / "resumen.json").read_text(encoding="utf-8"))
    assert guardado["importe_total"] == resumen["importe_total"] == 600.0


def test_una_sola_base_analitica_mongo(monkeypatch):
    """Issue #18: worker de outbox y análisis escriben en la misma base de MongoDB."""
    import inspect

    from app.config import mongo_db
    from scripts import dispatch_outbox

    monkeypatch.delenv("MONGO_DB", raising=False)
    assert mongo_db() == "craftcito_analytics"
    monkeypatch.setenv("MONGO_DB", "otra_base")
    assert mongo_db() == "otra_base"
    for modulo in (dispatch_outbox, analisis):
        fuente = inspect.getsource(modulo)
        assert "mongo_db()" in fuente
        assert "craftcito_analitica" not in fuente and '"craftcito_analytics"' not in fuente

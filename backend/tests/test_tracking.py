from app.tracking import PATH, tracking_at

def test_inicia_sin_conductor():
    result = tracking_at(0)
    assert result["stage"] == "buscando"
    assert result["real_gps"] is False

def test_dos_semaforos():
    assert tracking_at(30)["stage"] == "semaforo"
    assert tracking_at(85)["stage"] == "semaforo"

def test_entrega_completa():
    data = tracking_at(120)
    assert data["stage"] == "entregado"
    assert data["progress"] == 1
    assert len(data["route"]) == len(PATH)

"""La bitácora de accesos no expone correos ni contraseñas."""
import json
import logging

from app.bitacora import registrar, seudonimo_correo


def test_registro_json_sin_datos_personales(caplog):
    logger = logging.getLogger("craftcito.accesos")
    logger.propagate = True
    try:
        with caplog.at_level(logging.INFO, logger="craftcito.accesos"):
            registro = registrar("login_fallido", correo=seudonimo_correo("Ana@Example.org"))
    finally:
        logger.propagate = False
    linea = json.loads(caplog.records[-1].getMessage())
    assert linea["evento"] == "login_fallido" == registro["evento"]
    assert "ana@example.org" not in caplog.text.lower()
    assert linea["correo"] == seudonimo_correo("ana@example.org ")

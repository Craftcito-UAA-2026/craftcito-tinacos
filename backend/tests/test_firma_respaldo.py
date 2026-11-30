"""Firma Ed25519 de respaldos: íntegro, alterado y llave equivocada."""
import pytest

from scripts import firmar_respaldo as firma


def test_firma_valida_y_alteracion_detectada(tmp_path):
    privada, publica = firma.generar(tmp_path / "llaves")
    respaldo = tmp_path / "centro.sql.gz"
    respaldo.write_bytes(b"respaldo" * 1000)
    firma.firmar(respaldo, privada)
    firma.verificar(respaldo, publica)
    assert firma.main(["verificar", "--publica", str(publica), str(respaldo)]) == 0

    respaldo.write_bytes(b"respaldo alterado")
    with pytest.raises(firma.FirmaInvalidaError):
        firma.verificar(respaldo, publica)
    assert firma.main(["verificar", "--publica", str(publica), str(respaldo)]) == 1


def test_llave_de_otro_equipo_no_verifica(tmp_path):
    privada, _ = firma.generar(tmp_path / "a")
    _, otra_publica = firma.generar(tmp_path / "b")
    respaldo = tmp_path / "sur.sql.gz"
    respaldo.write_bytes(b"datos")
    assert firma.main(["firmar", "--llave", str(privada), str(respaldo)]) == 0
    with pytest.raises(firma.FirmaInvalidaError):
        firma.verificar(respaldo, otra_publica)

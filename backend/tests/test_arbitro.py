"""Reglas de elección y aislamiento del árbitro de conmutación (sin red)."""
import json

from scripts.arbitro_failover import (
    Arbitro, EstadoNodo, elegir_nuevo_primario, lista_sincrona, lsn_a_entero, nodos_a_aislar,
)


def test_lsn_se_compara_como_entero():
    assert lsn_a_entero(None) == 0
    assert lsn_a_entero("0/10") == 16
    assert lsn_a_entero("1/0") > lsn_a_entero("0/FFFFFFFF")


def test_gana_el_secundario_con_mas_datos():
    estados = [
        EstadoNodo("pg_primario", alcanzable=False),
        EstadoNodo("pg_replica_a", True, True, lsn=100),
        EstadoNodo("pg_replica_b", True, True, lsn=250),
    ]
    assert elegir_nuevo_primario(estados) == "pg_replica_b"


def test_empate_se_resuelve_por_nombre_y_sin_candidatos_no_elige():
    empate = [EstadoNodo("pg_replica_b", True, True, lsn=5),
              EstadoNodo("pg_replica_a", True, True, lsn=5)]
    assert elegir_nuevo_primario(empate) == "pg_replica_a"
    caidos = [EstadoNodo("pg_replica_a", alcanzable=False),
              EstadoNodo("pg_primario", True, False, lsn=9)]
    assert elegir_nuevo_primario(caidos) is None


def test_primario_anterior_que_regresa_se_aisla():
    estados = [EstadoNodo("pg_primario", True, False),
               EstadoNodo("pg_replica_b", True, False),
               EstadoNodo("pg_replica_a", True, True)]
    assert nodos_a_aislar(estados, primario="pg_replica_b") == ["pg_primario"]
    assert nodos_a_aislar(estados[1:], primario="pg_replica_b") == []
    # Ya aislado (solo lectura): no se vuelve a registrar en cada ciclo.
    estados[0].solo_lectura = True
    assert nodos_a_aislar(estados, primario="pg_replica_b") == []


def test_lista_sincrona_quorum():
    assert lista_sincrona(["pg_replica_a", "pg_replica_b"]) == "ANY 1 (pg_replica_a, pg_replica_b)"
    assert lista_sincrona([]) == ""


def test_directorio_de_primario_persiste(tmp_path):
    arbitro = Arbitro(["pg_primario", "pg_replica_a"], "u", "p", "r", "rp", tmp_path)
    assert arbitro.primario == "pg_primario"
    arbitro.primario = "pg_replica_a"
    arbitro._guardar_primario()
    assert json.loads((tmp_path / "primario_actual.json").read_text())["primario"] == "pg_replica_a"
    assert Arbitro(["pg_primario", "pg_replica_a"], "u", "p", "r", "rp", tmp_path).primario == \
        "pg_replica_a"


def test_nodo_inalcanzable(monkeypatch, tmp_path):
    import psycopg

    def falla(*_args, **_kwargs):
        raise psycopg.OperationalError("sin ruta")

    monkeypatch.setattr(psycopg, "connect", falla)
    arbitro = Arbitro(["pg_primario"], "u", "p", "r", "rp", tmp_path)
    estado = arbitro.sondear("pg_primario")
    assert estado.alcanzable is False and estado.es_primario is False

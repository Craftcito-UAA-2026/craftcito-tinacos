"""Árbitro de conmutación por error del laboratorio de replicación.

Vigila un primario y sus secundarios PostgreSQL (streaming replication):

1. Monitoreo: estado de cada nodo, réplicas conectadas, retraso, conexiones
   activas y tamaño de la base -> ``monitoreo.jsonl``.
2. Elección: si el primario no responde ``FALLOS_MAX`` veces seguidas, promueve
   al secundario alcanzable con el mayor LSN recibido (el que tiene más datos).
3. Reconfiguración: apunta los demás secundarios al nuevo primario y activa
   replicación síncrona ``ANY 1`` para no confirmar escrituras sin copia.
4. Aislamiento (fencing): si el primario anterior vuelve a la red sin ser el
   primario vigente, se deja en solo lectura para evitar dos primarios.

Postura CAP: se prioriza Consistencia; sin ninguna réplica síncrona viva el
primario espera antes de confirmar (pierde disponibilidad de escritura).
"""
from __future__ import annotations

import json
import os
import time
from dataclasses import asdict, dataclass, field
from datetime import datetime, timezone
from pathlib import Path

import psycopg
from psycopg import sql
from psycopg.rows import dict_row


class ArbitroError(Exception):
    """Fallo al reconfigurar un nodo durante la conmutación."""


@dataclass
class EstadoNodo:
    nombre: str
    alcanzable: bool
    en_recuperacion: bool | None = None
    lsn: int = 0
    conexiones: int = 0
    bytes_bd: int = 0
    replicas: list[dict] = field(default_factory=list)
    solo_lectura: bool = False

    @property
    def es_primario(self) -> bool:
        return self.alcanzable and self.en_recuperacion is False


def lsn_a_entero(lsn: str | None) -> int:
    """'16/B374D848' -> entero comparable. None (sin WAL) -> 0."""
    if not lsn:
        return 0
    alto, bajo = lsn.split("/")
    return (int(alto, 16) << 32) | int(bajo, 16)


def elegir_nuevo_primario(estados: list[EstadoNodo]) -> str | None:
    """Gana el secundario alcanzable con mayor LSN; empate -> nombre menor."""
    candidatos = [e for e in estados if e.alcanzable and e.en_recuperacion]
    if not candidatos:
        return None
    return sorted(candidatos, key=lambda e: (-e.lsn, e.nombre))[0].nombre


def nodos_a_aislar(estados: list[EstadoNodo], primario: str) -> list[str]:
    """Nodos que aceptan escrituras sin ser el primario vigente (split-brain)."""
    return [e.nombre for e in estados
            if e.es_primario and e.nombre != primario and not e.solo_lectura]


def lista_sincrona(nombres: list[str]) -> str:
    return f"ANY 1 ({', '.join(nombres)})" if nombres else ""


class Arbitro:
    def __init__(self, nodos: list[str], usuario: str, clave: str, repl_usuario: str,
                 repl_clave: str, directorio: Path, fallos_max: int = 3) -> None:
        self._nodos = nodos
        self._usuario = usuario
        self._clave = clave
        self._repl_usuario = repl_usuario
        self._repl_clave = repl_clave
        self._dir = directorio
        self._fallos_max = fallos_max
        self._fallos = 0
        self._dir.mkdir(parents=True, exist_ok=True)
        self.primario = self._leer_primario() or nodos[0]

    # -- persistencia del directorio de nodos ---------------------------------
    def _leer_primario(self) -> str | None:
        archivo = self._dir / "primario_actual.json"
        try:
            with archivo.open(encoding="utf-8") as handle:
                return json.load(handle)["primario"]
        except (FileNotFoundError, KeyError, json.JSONDecodeError):
            return None

    def _guardar_primario(self) -> None:
        with (self._dir / "primario_actual.json").open("w", encoding="utf-8") as handle:
            json.dump({"primario": self.primario, "desde": _ahora()}, handle)

    def _registrar(self, archivo: str, evento: dict) -> None:
        with (self._dir / archivo).open("a", encoding="utf-8") as handle:
            handle.write(json.dumps({"ts": _ahora(), **evento}, default=str) + "\n")
        print(json.dumps(evento, default=str), flush=True)

    # -- acceso DB-API ---------------------------------------------------------
    def _conectar(self, nodo: str) -> psycopg.Connection:
        return psycopg.connect(host=nodo, port=5432, dbname="tinacos_db", user=self._usuario,
                               password=self._clave, connect_timeout=2, autocommit=True,
                               row_factory=dict_row)

    def sondear(self, nodo: str) -> EstadoNodo:
        conn = None
        try:
            conn = self._conectar(nodo)
            with conn.cursor() as cur:
                cur.execute("""SELECT pg_is_in_recovery() AS rec,
                       CASE WHEN pg_is_in_recovery() THEN pg_last_wal_receive_lsn()
                            ELSE pg_current_wal_lsn() END::text AS lsn,
                       (SELECT count(*) FROM pg_stat_activity
                         WHERE datname = current_database()) AS conexiones,
                       pg_database_size(current_database()) AS bytes,
                       current_setting('default_transaction_read_only') = 'on' AS solo_lectura""")
                fila = cur.fetchone()
                replicas = []
                if not fila["rec"]:
                    cur.execute("""SELECT application_name, state, sync_state,
                                   replay_lag::text AS retraso FROM pg_stat_replication""")
                    replicas = cur.fetchall()
        except psycopg.OperationalError:
            return EstadoNodo(nodo, alcanzable=False)
        else:
            return EstadoNodo(nodo, True, fila["rec"], lsn_a_entero(fila["lsn"]),
                              fila["conexiones"], fila["bytes"], replicas, fila["solo_lectura"])
        finally:
            if conn is not None:
                conn.close()

    def _ejecutar(self, nodo: str, *sentencias: tuple[str | sql.Composed, tuple]) -> None:
        try:
            with self._conectar(nodo) as conn, conn.cursor() as cur:
                for sql, params in sentencias:
                    cur.execute(sql, params)
        except psycopg.Error as exc:
            raise ArbitroError(f"{nodo}: {exc}") from exc

    # -- acciones --------------------------------------------------------------
    def promover(self, nuevo: str, estados: list[EstadoNodo]) -> None:
        anterior = self.primario
        self._ejecutar(nuevo, ("SELECT pg_promote(wait => true, wait_seconds => 30)", ()))
        self.primario = nuevo
        self._guardar_primario()
        restantes = [e.nombre for e in estados
                     if e.alcanzable and e.en_recuperacion and e.nombre != nuevo]
        for nodo in restantes:
            conninfo = (f"host={nuevo} port=5432 user={self._repl_usuario} "
                        f"password={self._repl_clave} application_name={nodo}")
            self._ejecutar(nodo, (_alter_system("primary_conninfo", conninfo), ()),
                           ("ALTER SYSTEM SET primary_slot_name = ''", ()),
                           ("SELECT pg_reload_conf()", ()))
        self._configurar_sincronia(nuevo, restantes)
        self._registrar("eventos.jsonl", {"evento": "nuevo_primario", "anterior": anterior,
                                          "elegido": nuevo, "secundarios": restantes})

    def _configurar_sincronia(self, primario: str, secundarios: list[str]) -> None:
        self._ejecutar(primario,
                       (_alter_system("synchronous_standby_names",
                                      lista_sincrona(secundarios)), ()),
                       ("SELECT pg_reload_conf()", ()))

    def aislar(self, nodo: str) -> None:
        self._ejecutar(nodo, ("ALTER SYSTEM SET default_transaction_read_only = on", ()),
                       ("SELECT pg_reload_conf()", ()),
                       ("""SELECT pg_terminate_backend(pid) FROM pg_stat_activity
                           WHERE backend_type = 'client backend' AND pid <> pg_backend_pid()""", ()))
        self._registrar("eventos.jsonl", {"evento": "nodo_aislado", "nodo": nodo,
                                          "motivo": "primario anterior regresó a la red"})

    def ciclo(self) -> list[EstadoNodo]:
        estados = [self.sondear(n) for n in self._nodos]
        actual = next(e for e in estados if e.nombre == self.primario)
        self._registrar("monitoreo.jsonl", {"primario": self.primario,
                                            "nodos": [asdict(e) for e in estados]})
        if actual.es_primario:
            self._fallos = 0
            esperadas = sorted(r["application_name"] for r in actual.replicas)
            if esperadas and not any(r["sync_state"] in ("sync", "quorum")
                                     for r in actual.replicas):
                self._configurar_sincronia(self.primario, esperadas)
        else:
            self._fallos += 1
            if self._fallos >= self._fallos_max:
                elegido = elegir_nuevo_primario(estados)
                if elegido:
                    self.promover(elegido, estados)
                    self._fallos = 0
                else:
                    self._registrar("eventos.jsonl", {"evento": "sin_candidatos"})
        for nodo in nodos_a_aislar(estados, self.primario):
            self.aislar(nodo)
        return estados


def _alter_system(parametro: str, valor: str) -> sql.Composed:
    """ALTER SYSTEM no admite parámetros enlazados: se compone con un literal escapado."""
    return sql.SQL("ALTER SYSTEM SET {} = {}").format(sql.Identifier(parametro),
                                                     sql.Literal(valor))


def _ahora() -> str:
    return datetime.now(timezone.utc).isoformat()


def main() -> None:
    arbitro = Arbitro(
        nodos=os.environ["NODOS"].split(","),
        usuario=os.environ["POSTGRES_USER"],
        clave=os.environ["POSTGRES_PASSWORD"],
        repl_usuario=os.environ["REPL_USER"],
        repl_clave=os.environ["REPL_PASSWORD"],
        directorio=Path(os.environ.get("ESTADO_DIR", "runtime/arbitro")),
        fallos_max=int(os.environ.get("FALLOS_MAX", "3")),
    )
    intervalo = float(os.environ.get("INTERVALO_SEG", "2"))
    while True:
        try:
            arbitro.ciclo()
        except ArbitroError as exc:
            arbitro._registrar("eventos.jsonl", {"evento": "error", "detalle": str(exc)})
        time.sleep(intervalo)


if __name__ == "__main__":
    main()

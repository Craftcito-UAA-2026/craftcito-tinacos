"""Detección y reconciliación de promociones entre los tres fragmentos.

Guardar una promoción confirma en norte, centro y sur una tras otra (sin 2PC). Si una zona
cae justo entre dos confirmaciones, queda con la versión anterior y el mismo producto
tendría precios distintos según la zona. Este módulo lo detecta y lo corrige:

- Cada guardado escribe el MISMO ``actualizado_en`` en las tres zonas: es la versión.
- Se compara el contenido por ``codigo``; gana la versión más reciente y se copia a las
  zonas atrasadas o que no la tienen (las promociones nunca se borran, se desactivan).
- Si dos zonas tienen la misma versión con contenido distinto (edición manual por SQL) no
  se adivina cuál es la buena: se reporta como conflicto y un administrador la vuelve a
  guardar desde el panel.

Usa el mismo bloqueo consultivo que ``promociones.guardar``, en el mismo orden de zonas, así
que nunca ve un guardado a medias ni se interbloquea con él. Solo necesita la cuenta de
servicio de la API (SELECT, INSERT, UPDATE sobre promociones).
"""
from __future__ import annotations

import os
import threading
from contextlib import ExitStack
from dataclasses import dataclass
from datetime import datetime

import psycopg

from app.bitacora import registrar
from app.config import ZONES
from app.db import connect
from app.promociones import BLOQUEO, COLUMNAS, ORIGEN

CAMPOS = ("nombre", "porcentaje", "inicio", "fin", "activa", "categoria", "sku")


@dataclass(frozen=True)
class Version:
    actualizado_en: datetime
    contenido: tuple   # valores de CAMPOS


@dataclass(frozen=True)
class Diferencia:
    codigo: str
    fuente: str | None            # zona con la versión vigente; None = conflicto
    atrasadas: tuple[str, ...]    # zonas que no coinciden con la fuente


def comparar(por_zona: dict[str, dict[str, Version]]) -> list[Diferencia]:
    """Compara el contenido de las zonas leídas. Función pura."""
    diferencias = []
    for codigo in sorted({c for promos in por_zona.values() for c in promos}):
        versiones = {zona: promos.get(codigo) for zona, promos in por_zona.items()}
        presentes = {zona: v for zona, v in versiones.items() if v}
        if len(presentes) == len(versiones) and len({v.contenido for v in presentes.values()}) == 1:
            continue
        reciente = max(v.actualizado_en for v in presentes.values())
        candidatas = {zona: v for zona, v in presentes.items() if v.actualizado_en == reciente}
        if len({v.contenido for v in candidatas.values()}) > 1:
            diferencias.append(Diferencia(codigo, None, tuple(versiones)))
            continue
        fuente, vigente = next(iter(candidatas.items()))
        diferencias.append(Diferencia(codigo, fuente, tuple(
            zona for zona, v in versiones.items() if v is None or v.contenido != vigente.contenido)))
    return diferencias


def _leer(cur) -> dict[str, Version]:
    cur.execute(f"SELECT pr.actualizado_en, {COLUMNAS} {ORIGEN}")
    return {f["codigo"]: Version(f["actualizado_en"], tuple(f[c] for c in CAMPOS)) for f in cur.fetchall()}


def _copiar(cur, codigo: str, version: Version) -> str | None:
    """Escribe la versión vigente en la zona del cursor; devuelve el motivo si no se puede."""
    v = dict(zip(CAMPOS, version.contenido, strict=True))
    if v["categoria"]:
        cur.execute("SELECT id FROM categorias WHERE nombre=%s", (v["categoria"],))
    else:
        cur.execute("SELECT id FROM productos WHERE sku=%s", (v["sku"],))
    objetivo = cur.fetchone()
    if not objetivo:
        return f"no existe {v['categoria'] or v['sku']} en la zona (¿falta cargar el catálogo?)"
    cat_id, prod_id = (objetivo["id"], None) if v["categoria"] else (None, objetivo["id"])
    cur.execute("""INSERT INTO promociones(codigo,nombre,porcentaje,categoria_id,producto_id,inicio,fin,
                                           activa,actualizado_en)
                   VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)
                   ON CONFLICT (codigo) DO UPDATE SET nombre=EXCLUDED.nombre, porcentaje=EXCLUDED.porcentaje,
                       categoria_id=EXCLUDED.categoria_id, producto_id=EXCLUDED.producto_id,
                       inicio=EXCLUDED.inicio, fin=EXCLUDED.fin, activa=EXCLUDED.activa,
                       actualizado_en=EXCLUDED.actualizado_en""",
                (codigo, v["nombre"], v["porcentaje"], cat_id, prod_id, v["inicio"], v["fin"], v["activa"],
                 version.actualizado_en))
    return None


def revisar(aplicar: bool) -> dict:
    """Compara las tres zonas y, con ``aplicar``, corrige las atrasadas.

    Una zona sin respuesta no impide revisar las demás; se alinea en la siguiente revisión.
    """
    corregidas, pendientes, sin_respuesta = [], [], []
    with ExitStack() as pila:
        abiertas = {}
        for zona in ZONES:
            try:
                conn = pila.enter_context(connect(zona))
                cur = pila.enter_context(conn.cursor())
                if aplicar:
                    cur.execute("SET LOCAL lock_timeout = '5s'")
                    cur.execute("SELECT pg_advisory_xact_lock(hashtext(%s))", (BLOQUEO,))
                abiertas[zona] = (conn, cur, _leer(cur))
            except psycopg.OperationalError:
                sin_respuesta.append(zona)
        leidas = {zona: promos for zona, (_, _, promos) in abiertas.items()}
        diferencias = comparar(leidas)
        tocadas: dict[str, list[dict]] = {}
        for dif in diferencias:
            if dif.fuente is None:
                pendientes.append({"codigo": dif.codigo, "zonas": list(dif.atrasadas),
                                   "motivo": "misma versión con contenido distinto: vuelve a guardarla en el panel"})
                continue
            for zona in dif.atrasadas if aplicar else ():
                motivo = _copiar(abiertas[zona][1], dif.codigo, leidas[dif.fuente][dif.codigo])
                if motivo:
                    pendientes.append({"codigo": dif.codigo, "zonas": [zona], "motivo": motivo})
                else:
                    tocadas.setdefault(zona, []).append(
                        {"codigo": dif.codigo, "zona": zona, "fuente": dif.fuente})
        for zona, cambios in tocadas.items():
            try:
                abiertas[zona][0].commit()
                corregidas += cambios
            except psycopg.Error:
                sin_respuesta.append(zona)
    return {
        "alineadas": not sin_respuesta and not pendientes and (aplicar or not diferencias),
        "diferencias": [{"codigo": d.codigo, "fuente": d.fuente, "atrasadas": list(d.atrasadas)}
                        for d in diferencias],
        "corregidas": corregidas, "pendientes": pendientes, "sin_respuesta": sin_respuesta,
    }


class Vigilante:
    """Revisa y corrige periódicamente desde la API; anota en la bitácora solo los cambios."""

    def __init__(self, intervalo: float) -> None:
        self.intervalo = intervalo
        self._detener = threading.Event()
        self._hilo = threading.Thread(target=self._ciclo, name="alineacion-promociones", daemon=True)
        self._anterior: object = None

    def iniciar(self) -> None:
        self._hilo.start()

    def detener(self) -> None:
        self._detener.set()
        self._hilo.join(timeout=5)

    def paso(self) -> None:
        try:
            r = revisar(aplicar=True)
        except Exception as exc:  # el vigilante nunca debe tirar la API
            estado: object = type(exc).__name__
            if estado != self._anterior:
                registrar("promociones_revision_fallida", error=estado)
            self._anterior = estado
            return
        if r["corregidas"]:
            registrar("promociones_reconciliadas", cambios=r["corregidas"])
        estado = (r["pendientes"], r["sin_respuesta"])
        if estado != self._anterior and any(estado):
            registrar("promociones_desalineadas", pendientes=r["pendientes"], sin_respuesta=r["sin_respuesta"])
        self._anterior = estado

    def _ciclo(self) -> None:
        while not self._detener.is_set():
            self.paso()
            self._detener.wait(self.intervalo)


def vigilante_del_entorno() -> Vigilante | None:
    """PROMOCIONES_REVISION_SEG > 0 lo activa (Compose usa 60); apagado en pruebas unitarias."""
    try:
        intervalo = float(os.environ.get("PROMOCIONES_REVISION_SEG", "0"))
    except ValueError:
        intervalo = 0
    return Vigilante(max(intervalo, 5)) if intervalo > 0 else None

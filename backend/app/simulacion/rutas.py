"""Endpoints del simulador de entregas (mapa, flota, repartidor y controles)."""
from __future__ import annotations

import os
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app.auth import require_admin, require_driver, require_staff
from app.simulacion import mapa
from app.simulacion.motor import Hilo, Motor
from app.simulacion.repositorio import RepositorioPostgres

router = APIRouter()
_estado: dict = {"motor": None, "hilo": None}


def iniciar() -> None:
    """Arranca el motor si SIM_ACTIVO=1 (una sola instancia de la API por diseño)."""
    if os.environ.get("SIM_ACTIVO") != "1" or _estado["motor"] is not None:
        return
    motor = Motor(RepositorioPostgres(), factor=int(os.environ.get("SIM_FACTOR", "60")))
    hilo = Hilo(motor)
    _estado.update(motor=motor, hilo=hilo)
    hilo.iniciar()


def detener() -> None:
    if _estado["hilo"] is not None:
        _estado["hilo"].detener()
    _estado.update(motor=None, hilo=None)


def motor_actual() -> Motor | None:
    return _estado["motor"]


def _motor() -> Motor:
    motor = motor_actual()
    if motor is None:
        raise HTTPException(503, "El simulador de entregas está apagado (SIM_ACTIVO=1 para activarlo)")
    return motor


class ConexionInput(BaseModel):
    en_linea: bool


class OfertaInput(BaseModel):
    aceptar: bool


class EntregaInput(BaseModel):
    codigo: str = Field(pattern=r"^\d{4}$")


class AutoInput(BaseModel):
    activo: bool


class ControlInput(BaseModel):
    accion: Literal["generar_pedido", "cerrar_calle", "abrir_calles", "velocidad",
                    "bots_aceptan", "pedidos_automaticos"]
    valor: int | bool | None = None


@router.get("/v1/sim/mapa")
def mapa_simulado():
    """Público: geometría del mapa esquemático (no contiene datos de clientes)."""
    motor = motor_actual()
    return mapa.datos_mapa(motor.bloqueados if motor else set())


@router.get("/v1/sim/estado")
def estado_simulador():
    motor = motor_actual()
    return {"activo": motor is not None, "hora": motor.hora() if motor else None, "simulation": True}


@router.get("/v1/sim/flota")
def flota(_: dict = Depends(require_staff)):
    return _motor().flota()


@router.post("/v1/sim/control")
def control(body: ControlInput, _: dict = Depends(require_admin)):
    motor = _motor()
    if body.accion == "generar_pedido":
        creado = motor.generar_pedido()
        if creado is None:
            raise HTTPException(409, "No se pudo generar el pedido (sin existencias)")
        # El código de entrega es del cliente: administración no lo recibe.
        return {"pedido": {k: v for k, v in creado.items() if k != "codigo_entrega"}}
    if body.accion == "cerrar_calle":
        return {"cerrada": motor.cerrar_calle()}
    if body.accion == "abrir_calles":
        motor.abrir_calles()
        return {"ok": True}
    with motor.lock:
        if body.accion == "velocidad":
            if body.valor not in (30, 60, 120):
                raise HTTPException(422, "Velocidad válida: 30, 60 o 120")
            motor.factor = int(body.valor)
        elif body.accion == "bots_aceptan":
            motor.bots_aceptan = bool(body.valor)
        elif body.accion == "pedidos_automaticos":
            motor.pedidos_automaticos = bool(body.valor)
            motor.proximo_automatico = motor.rt + 3
    return {"ok": True}


@router.get("/v1/driver/sim")
def estado_repartidor(driver: dict = Depends(require_driver)):
    try:
        return _motor().estado_repartidor(driver["id"])
    except LookupError as exc:
        raise HTTPException(409, str(exc)) from None


@router.post("/v1/driver/sim/conexion")
def conexion(body: ConexionInput, driver: dict = Depends(require_driver)):
    try:
        r = _motor().conectar(driver["id"], body.en_linea)
    except LookupError as exc:
        raise HTTPException(409, str(exc)) from None
    except ValueError as exc:
        raise HTTPException(409, str(exc)) from None
    return {"en_linea": r.en_linea}


@router.post("/v1/driver/sim/oferta")
def oferta(body: OfertaInput, driver: dict = Depends(require_driver)):
    try:
        aceptado = _motor().responder_oferta(driver["id"], body.aceptar)
    except LookupError as exc:
        raise HTTPException(409, str(exc)) from None
    return {"aceptado": aceptado}


@router.post("/v1/driver/sim/entregar")
def entregar(body: EntregaInput, driver: dict = Depends(require_driver)):
    try:
        p = _motor().confirmar_entrega(driver["id"], body.codigo)
    except LookupError as exc:
        raise HTTPException(409, str(exc)) from None
    except PermissionError as exc:
        raise HTTPException(422, str(exc)) from None
    return {"zona": p.zona, "pedido_id": p.pedido_id, "estado": "entregado"}


@router.post("/v1/driver/sim/auto")
def auto(body: AutoInput, driver: dict = Depends(require_driver)):
    try:
        _motor().auto_aceptar(driver["id"], body.activo)
    except LookupError as exc:
        raise HTTPException(409, str(exc)) from None
    return {"auto_aceptar": body.activo}

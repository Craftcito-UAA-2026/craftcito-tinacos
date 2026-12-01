"""Límite de intentos en la propia API (no depende de que haya un nginx delante).

- Por IP: máximo 5 peticiones por minuto a inicio de sesión y registro.
- Por cuenta: tras 10 inicios de sesión fallidos en 15 minutos la cuenta se
  bloquea 15 minutos, aunque el atacante cambie de IP.

Vive en memoria del proceso: suficiente para una sola instancia de la API
(igual que el simulador). Con varias réplicas habría que moverlo a Redis.
"""
from __future__ import annotations

import os
import threading
import time
from collections import defaultdict, deque

from fastapi import HTTPException, Request


class Ventana:
    """Cuenta eventos por clave dentro de una ventana deslizante."""

    def __init__(self, maximo: int, segundos: float, reloj=time.monotonic) -> None:
        self.maximo, self.segundos, self.reloj = maximo, segundos, reloj
        self._eventos: dict[str, deque] = defaultdict(deque)
        self._lock = threading.Lock()

    def _limpiar(self, cola: deque, ahora: float) -> None:
        while cola and ahora - cola[0] >= self.segundos:
            cola.popleft()

    def excedido(self, clave: str) -> float | None:
        """Segundos que faltan para volver a intentar, o None si aún hay cupo."""
        with self._lock:
            ahora = self.reloj()
            cola = self._eventos[clave]
            self._limpiar(cola, ahora)
            if len(cola) >= self.maximo:
                return max(1.0, self.segundos - (ahora - cola[0]))
            return None

    def registrar(self, clave: str) -> None:
        with self._lock:
            ahora = self.reloj()
            cola = self._eventos[clave]
            self._limpiar(cola, ahora)
            cola.append(ahora)
            if len(self._eventos) > 50_000:  # evita crecer sin control ante muchas IP
                for k in [k for k, v in self._eventos.items() if not v][:10_000]:
                    del self._eventos[k]

    def limpiar(self, clave: str) -> None:
        with self._lock:
            self._eventos.pop(clave, None)


def _entero(nombre: str, defecto: int) -> int:
    try:
        return int(os.environ.get(nombre, defecto))
    except ValueError:
        return defecto


por_ip = Ventana(_entero("LIMITE_LOGIN_POR_MINUTO", 5), 60)
fallos_por_cuenta = Ventana(_entero("LIMITE_FALLOS_CUENTA", 10), 15 * 60)


def ip_cliente(request: Request) -> str:
    """IP real; uvicorn con --proxy-headers ya la toma de X-Forwarded-For del proxy confiable."""
    return request.client.host if request.client else "desconocida"


def _rechazar(espera: float) -> None:
    raise HTTPException(429, "Demasiados intentos; espera un momento e inténtalo de nuevo",
                        headers={"Retry-After": str(int(espera) + 1)})


def proteger_autenticacion(request: Request) -> None:
    """Dependencia de FastAPI para las rutas de inicio de sesión y registro."""
    clave = ip_cliente(request)
    espera = por_ip.excedido(clave)
    if espera is not None:
        from app.bitacora import registrar
        registrar("limite_excedido", ip=clave, ruta=request.url.path)
        _rechazar(espera)
    por_ip.registrar(clave)


def cuenta_bloqueada(correo: str) -> None:
    espera = fallos_por_cuenta.excedido(correo)
    if espera is not None:
        _rechazar(espera)

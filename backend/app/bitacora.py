"""Bitácora de accesos al sistema (JSON por línea en stdout -> `docker compose logs api`).

Registra inicios de sesión, fallos y accesos denegados por rol. Nunca escribe
contraseñas ni tokens; el correo se reduce a un seudónimo para no exponer datos
personales en los registros.
"""
import hashlib
import json
import logging
from datetime import datetime, timezone

_logger = logging.getLogger("craftcito.accesos")
if not _logger.handlers:
    _manejador = logging.StreamHandler()
    _manejador.setFormatter(logging.Formatter("%(message)s"))
    _logger.addHandler(_manejador)
    _logger.setLevel(logging.INFO)
    _logger.propagate = False


def seudonimo_correo(email: str) -> str:
    return "C-" + hashlib.sha256(email.strip().lower().encode()).hexdigest()[:12]


def registrar(evento: str, **datos) -> dict:
    registro = {"ts": datetime.now(timezone.utc).isoformat(), "evento": evento, **datos}
    _logger.info(json.dumps(registro, ensure_ascii=False))
    return registro

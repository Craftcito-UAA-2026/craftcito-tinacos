"""Conexiones explícitas por zona; los datos NO se replican automáticamente."""
from contextlib import contextmanager
from typing import Iterator

import psycopg
from psycopg.rows import dict_row
from app.config import ZONES, dsn

@contextmanager
def connect(zone: str) -> Iterator[psycopg.Connection]:
    if zone not in ZONES:
        raise ValueError("Zona desconocida")
    with psycopg.connect(dsn(zone), row_factory=dict_row, connect_timeout=5) as conn:
        yield conn

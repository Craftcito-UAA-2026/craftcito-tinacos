"""Configuración: los secretos se suministran por variables de entorno."""
import os
from urllib.parse import quote_plus

ZONES = ("norte", "centro", "sur")

def dsn(zone: str) -> str:
    if zone not in ZONES:
        raise ValueError("Zona desconocida")
    user = quote_plus(os.environ.get("DB_USER", "craftcito"))
    password = quote_plus(os.environ.get("DB_PASSWORD", ""))
    host = os.environ.get(f"DB_{zone.upper()}_HOST", "localhost")
    default_port = {"norte": "5433", "centro": "5434", "sur": "5435"}[zone]
    port = os.environ.get(f"DB_{zone.upper()}_PORT", os.environ.get("DB_PORT", default_port))
    return f"postgresql://{user}:{password}@{host}:{port}/tinacos_db"

def mongo_uri() -> str:
    user = quote_plus(os.environ.get("MONGO_USER", "craftcito"))
    password = quote_plus(os.environ.get("MONGO_PASSWORD", ""))
    host = os.environ.get("MONGO_HOST", "localhost")
    port = "27017" if host != "localhost" else "27018"
    return f"mongodb://{user}:{password}@{host}:{port}/?authSource=admin"

def jwt_secret() -> str:
    secret = os.environ.get("JWT_SECRET", "")
    if len(secret) < 32 or secret.startswith("CAMBIAR_"):
        raise RuntimeError("Configura JWT_SECRET aleatorio >=32 caracteres en .env")
    return secret


# Única base analítica de MongoDB (Issue #18). Se conserva el nombre que ya usaba el
# worker de outbox para no dejar huérfanos los eventos ya copiados.
MONGO_DB_PREDETERMINADA = "craftcito_analytics"


def mongo_db() -> str:
    return os.environ.get("MONGO_DB", MONGO_DB_PREDETERMINADA)

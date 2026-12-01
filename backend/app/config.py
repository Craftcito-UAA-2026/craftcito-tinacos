"""Configuración: los secretos se suministran por variables de entorno."""
import os
from urllib.parse import quote_plus

ZONES = ("norte", "centro", "sur")

def en_produccion() -> bool:
    return os.environ.get("ENTORNO", "").lower() in ("produccion", "production")


def cors_origins() -> list[str]:
    """Orígenes permitidos; en producción se rechaza '*' y solo se aceptan HTTPS."""
    origenes = [x.strip() for x in os.environ.get("CORS_ORIGINS", "http://localhost:8085").split(",") if x.strip()]
    if en_produccion():
        if "*" in origenes:
            raise RuntimeError("CORS_ORIGINS='*' no se permite en producción")
        inseguros = [o for o in origenes if not o.startswith("https://")]
        if inseguros:
            raise RuntimeError(f"En producción CORS_ORIGINS debe usar HTTPS: {inseguros}")
    return origenes


def dsn(zone: str) -> str:
    """Cadena de conexión del fragmento. DB_<ZONA>_URL la reemplaza completa (servicios
    administrados); DB_SSLMODE=require obliga a cifrar con TLS la conexión a PostgreSQL."""
    if zone not in ZONES:
        raise ValueError("Zona desconocida")
    completa = os.environ.get(f"DB_{zone.upper()}_URL")
    sslmode = os.environ.get("DB_SSLMODE")
    if completa:
        if sslmode and "sslmode=" not in completa:
            completa += ("&" if "?" in completa else "?") + f"sslmode={sslmode}"
        return completa
    user = quote_plus(os.environ.get("DB_USER", "craftcito"))
    password = quote_plus(os.environ.get("DB_PASSWORD", ""))
    host = os.environ.get(f"DB_{zone.upper()}_HOST", "localhost")
    default_port = {"norte": "5433", "centro": "5434", "sur": "5435"}[zone]
    port = os.environ.get(f"DB_{zone.upper()}_PORT", os.environ.get("DB_PORT", default_port))
    base = f"postgresql://{user}:{password}@{host}:{port}/tinacos_db"
    return f"{base}?sslmode={sslmode}" if sslmode else base

def mongo_uri() -> str:
    if os.environ.get("MONGO_URL"):
        return os.environ["MONGO_URL"]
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

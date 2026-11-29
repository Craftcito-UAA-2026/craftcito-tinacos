"""Contraseñas Argon2 y JWT firmados; autorización por rol."""
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pwdlib import PasswordHash

from app.bitacora import registrar
from app.config import jwt_secret
from app.db import connect

pwd = PasswordHash.recommended()
bearer = HTTPBearer(auto_error=False)

def hash_password(plain: str) -> str:
    return pwd.hash(plain)

def verify_password(plain: str, hashed: str) -> bool:
    return pwd.verify(plain, hashed)

def issue_token(user_id: int, role: str) -> str:
    claims = {"sub": str(user_id), "role": role, "exp": datetime.now(timezone.utc) + timedelta(hours=4)}
    return jwt.encode(claims, jwt_secret(), algorithm="HS256")

def current_user(credentials: HTTPAuthorizationCredentials | None = Depends(bearer)) -> dict:
    if credentials is None:
        raise HTTPException(401, "Inicia sesión")
    try:
        claims = jwt.decode(credentials.credentials, jwt_secret(), algorithms=["HS256"])
        user_id = int(claims["sub"])
    except (jwt.PyJWTError, ValueError, KeyError):
        registrar("token_invalido")
        raise HTTPException(401, "Token inválido") from None
    with connect("centro") as conn, conn.cursor() as cur:
        cur.execute("SELECT id, nombre, email, rol FROM usuarios WHERE id=%s", (user_id,))
        user = cur.fetchone()
    if not user:
        raise HTTPException(401, "Usuario inexistente")
    return user

def require_admin(user: dict = Depends(current_user)) -> dict:
    if user["rol"] != "admin":
        registrar("acceso_denegado", usuario_id=user["id"], rol=user["rol"], requiere="admin")
        raise HTTPException(403, "Solo administración")
    return user


def require_driver(user: dict = Depends(current_user)) -> dict:
    if user["rol"] != "repartidor":
        registrar("acceso_denegado", usuario_id=user["id"], rol=user["rol"], requiere="repartidor")
        raise HTTPException(403, "Solo repartidores")
    return user


def require_staff(user: dict = Depends(current_user)) -> dict:
    if user["rol"] not in ("admin", "operador"):
        registrar("acceso_denegado", usuario_id=user["id"], rol=user["rol"], requiere="staff")
        raise HTTPException(403, "Permisos insuficientes")
    return user

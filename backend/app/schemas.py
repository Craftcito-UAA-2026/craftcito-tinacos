"""Validaciones de entrada y contrato OpenAPI."""
from typing import Literal
from pydantic import BaseModel, EmailStr, Field

Zone = Literal["norte", "centro", "sur"]

class RegisterInput(BaseModel):
    nombre: str = Field(min_length=2, max_length=100)
    email: EmailStr
    password: str = Field(min_length=10, max_length=128)

class LoginInput(BaseModel):
    email: EmailStr
    password: str

class CartLine(BaseModel):
    producto_id: int = Field(gt=0)
    cantidad: int = Field(gt=0, le=20)

class OrderInput(BaseModel):
    zona: Zone
    sucursal_id: int = Field(gt=0)
    items: list[CartLine] = Field(min_length=1, max_length=30)
    # Esquina de entrega en el mapa simulado (0–48); opcional.
    destino_nodo: int | None = Field(default=None, ge=0, le=48)

class DriverCreateInput(BaseModel):
    nombre: str = Field(min_length=2, max_length=100)
    email: EmailStr
    password: str = Field(min_length=10, max_length=128)


class AssignDeliveryInput(BaseModel):
    repartidor_usuario_id: int = Field(gt=0)


DeliveryStage = Literal["aceptado", "recogido", "en_ruta", "entregado"]


class DeliveryProgressInput(BaseModel):
    estado: DeliveryStage


class StockAdjustment(BaseModel):
    zona: Zone
    sucursal_id: int = Field(gt=0)
    producto_id: int = Field(gt=0)
    delta: int = Field(ge=-10000, le=10000)

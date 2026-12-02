"""Validaciones de entrada y contrato OpenAPI."""
from decimal import Decimal
from typing import Literal

from pydantic import AwareDatetime, BaseModel, ConfigDict, EmailStr, Field

Zone = Literal["norte", "centro", "sur"]

class RegisterInput(BaseModel):
    nombre: str = Field(min_length=2, max_length=100)
    email: EmailStr
    password: str = Field(min_length=10, max_length=128)

class LoginInput(BaseModel):
    email: EmailStr
    password: str

class CartLine(BaseModel):
    model_config = ConfigDict(extra="forbid")   # el cliente no puede enviar precios
    producto_id: int = Field(gt=0)
    cantidad: int = Field(gt=0, le=20)

class QuoteInput(BaseModel):
    """Vista previa: solo producto y cantidad. Precios y descuentos los calcula la API."""
    model_config = ConfigDict(extra="forbid")   # rechaza 'precio', 'descuento', etc.
    zona: Zone
    sucursal_id: int = Field(gt=0)
    items: list[CartLine] = Field(min_length=1, max_length=30)


class OrderInput(QuoteInput):
    """Confirmación. ``total_esperado`` y ``clave_idempotencia`` son obligatorios: sin ellos no se
    puede garantizar que el cliente acepta el precio vigente ni que un reintento no duplique."""
    # Esquina de entrega en el mapa simulado (0–48); opcional.
    destino_nodo: int | None = Field(default=None, ge=0, le=48)
    # Total que el cliente vio en la vista previa: solo se COMPARA con el que calcula la
    # API; si difiere, no se registra nada y se devuelve la cotización nueva.
    total_esperado: str = Field(pattern=r"^\d{1,10}\.\d{2}$")
    # Una clave por intento de compra: un reintento devuelve el mismo pedido.
    clave_idempotencia: str = Field(pattern=r"^[A-Za-z0-9-]{16,64}$")


class PromotionInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    codigo: str = Field(pattern=r"^[a-z0-9][a-z0-9-]{2,40}$")
    nombre: str = Field(min_length=3, max_length=80)
    porcentaje: Decimal = Field(gt=0, le=90, max_digits=5, decimal_places=2)
    categoria: str | None = Field(default=None, min_length=2, max_length=100)
    sku: str | None = Field(default=None, min_length=2, max_length=40)
    inicio: AwareDatetime
    fin: AwareDatetime
    activa: bool = True


class PromotionStateInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    activa: bool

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

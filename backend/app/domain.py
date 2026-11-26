"""Reglas de negocio puras y comprobables sin contenedores."""
from dataclasses import dataclass
from decimal import Decimal

class StockInsuficienteError(Exception):
    """No existen unidades suficientes."""

class PedidoInvalidoError(Exception):
    """Solicitud de pedido inválida."""

@dataclass(frozen=True)
class Producto:
    sku: str
    nombre: str
    precio: Decimal

    def etiqueta(self) -> str:
        return self.nombre

@dataclass(frozen=True)
class Tinaco(Producto):
    litros: int = 1100

    def etiqueta(self) -> str:
        return f"{self.nombre} · {self.litros} L"

@dataclass(frozen=True)
class Accesorio(Producto):
    tipo: str = "General"

    def etiqueta(self) -> str:
        return f"{self.nombre} · {self.tipo}"


def calcular_total(lineas: list[tuple[Decimal, int]]) -> Decimal:
    if not lineas or any(cantidad <= 0 or precio < 0 for precio, cantidad in lineas):
        raise PedidoInvalidoError("El carrito debe tener artículos válidos")
    return sum((precio * cantidad for precio, cantidad in lineas), Decimal("0.00"))


def simular_compra(stock: int, cantidad: int) -> int:
    if cantidad <= 0:
        raise PedidoInvalidoError("Cantidad positiva obligatoria")
    if stock < cantidad:
        raise StockInsuficienteError("No quedan unidades suficientes")
    return stock - cantidad

@dataclass(frozen=True)
class Cliente:
    id: int
    nombre: str
    email: str

@dataclass(frozen=True)
class Repartidor:
    alias: str
    ficticio: bool = True

@dataclass(frozen=True)
class Pedido:
    id: int
    cliente_id: int
    zona: str
    total: Decimal

@dataclass(frozen=True)
class Entrega:
    pedido_id: int
    estado: str = "sin_asignar"

class Inventario:
    """POO en memoria con encapsulamiento; la autoridad real es PostgreSQL."""

    def __init__(self, existencias: int) -> None:
        if existencias < 0:
            raise ValueError("El stock no puede ser negativo")
        self._existencias = existencias

    @property
    def existencias(self) -> int:
        return self._existencias

    def retirar(self, cantidad: int) -> None:
        self._existencias = simular_compra(self._existencias, cantidad)

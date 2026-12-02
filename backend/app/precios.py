"""Reglas de precio y promociones (puras, sin base de datos).

FastAPI es la única autoridad de precios: el cliente envía solo producto y cantidad.
Reglas:
- Dinero siempre en ``Decimal`` (NUMERIC en PostgreSQL), nunca en float.
- Redondeo comercial a centavos: ROUND_HALF_UP sobre el precio UNITARIO con descuento.
  El importe de la línea es precio_unitario_final × cantidad (exacto, sin re-redondeo),
  así el ticket cuadra línea por línea.
- Una sola promoción por producto (no se acumulan): si aplican varias (de producto y
  de categoría) gana la de mayor porcentaje; en empate, la de código menor (determinista).
- Porcentaje permitido: mayor que 0 y como máximo 90 %. Nunca hay importes negativos.
- Solo cuentan promociones activas y vigentes: inicio <= ahora < fin.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from decimal import ROUND_HALF_UP, Decimal

CENTAVO = Decimal("0.01")
PORCENTAJE_MAXIMO = Decimal("90")


class PrecioInvalidoError(ValueError):
    """Precio, porcentaje o cantidad fuera de las reglas."""


def redondear(valor: Decimal) -> Decimal:
    return valor.quantize(CENTAVO, rounding=ROUND_HALF_UP)


@dataclass(frozen=True)
class Promocion:
    codigo: str
    nombre: str
    porcentaje: Decimal
    inicio: datetime
    fin: datetime
    activa: bool = True
    categoria: str | None = None
    sku: str | None = None

    def __post_init__(self) -> None:
        validar_porcentaje(self.porcentaje)
        if (self.categoria is None) == (self.sku is None):
            raise PrecioInvalidoError("La promoción aplica a una categoría o a un producto, no a ambos")
        if self.fin <= self.inicio:
            raise PrecioInvalidoError("La promoción debe terminar después de empezar")

    def vigente(self, ahora: datetime) -> bool:
        return self.activa and self.inicio <= ahora < self.fin

    def aplica_a(self, sku: str, categoria: str) -> bool:
        return self.sku == sku if self.sku is not None else self.categoria == categoria


def validar_porcentaje(porcentaje: Decimal) -> Decimal:
    if not isinstance(porcentaje, Decimal):
        raise PrecioInvalidoError("El porcentaje debe ser Decimal")
    if not porcentaje.is_finite() or porcentaje <= 0 or porcentaje > PORCENTAJE_MAXIMO:
        raise PrecioInvalidoError("El porcentaje debe ser mayor que 0 y como máximo 90")
    if porcentaje != porcentaje.quantize(CENTAVO):
        raise PrecioInvalidoError("El porcentaje admite como máximo dos decimales")
    return porcentaje


def mejor_promocion(promociones: list[Promocion], sku: str, categoria: str,
                    ahora: datetime) -> Promocion | None:
    candidatas = [p for p in promociones if p.vigente(ahora) and p.aplica_a(sku, categoria)]
    if not candidatas:
        return None
    return sorted(candidatas, key=lambda p: (-p.porcentaje, p.codigo))[0]


def precio_con_descuento(precio: Decimal, porcentaje: Decimal | None) -> Decimal:
    if not isinstance(precio, Decimal) or not precio.is_finite() or precio < 0:
        raise PrecioInvalidoError("Precio base inválido")
    if porcentaje is None:
        return redondear(precio)
    validar_porcentaje(porcentaje)
    final = redondear(precio * (Decimal(100) - porcentaje) / Decimal(100))
    return max(final, Decimal("0.00"))


@dataclass(frozen=True)
class LineaCotizada:
    producto_id: int
    sku: str
    nombre: str
    categoria: str
    imagen: str | None
    cantidad: int
    precio_original: Decimal
    precio_unitario: Decimal
    descuento_pct: Decimal
    promocion_codigo: str | None
    promocion_nombre: str | None
    existencias: int

    @property
    def importe(self) -> Decimal:
        return self.precio_unitario * self.cantidad

    @property
    def importe_original(self) -> Decimal:
        return self.precio_original * self.cantidad

    @property
    def ahorro(self) -> Decimal:
        return self.importe_original - self.importe

    @property
    def disponible(self) -> bool:
        return self.existencias >= self.cantidad


def cotizar_linea(producto_id: int, sku: str, nombre: str, categoria: str, imagen: str | None,
                  precio: Decimal, cantidad: int, existencias: int,
                  promocion: Promocion | None) -> LineaCotizada:
    if cantidad <= 0:
        raise PrecioInvalidoError("Cantidad positiva obligatoria")
    pct = promocion.porcentaje if promocion else None
    return LineaCotizada(
        producto_id=producto_id, sku=sku, nombre=nombre, categoria=categoria, imagen=imagen,
        cantidad=cantidad, precio_original=redondear(precio),
        precio_unitario=precio_con_descuento(precio, pct),
        descuento_pct=pct or Decimal("0"), promocion_codigo=promocion.codigo if promocion else None,
        promocion_nombre=promocion.nombre if promocion else None, existencias=existencias)


@dataclass(frozen=True)
class Totales:
    subtotal: Decimal       # suma a precio original
    descuento: Decimal      # ahorro total
    envio: Decimal
    total: Decimal          # lo que se cobra


def totales(lineas: list[LineaCotizada], envio: Decimal = Decimal("0.00")) -> Totales:
    if not lineas:
        raise PrecioInvalidoError("El carrito debe tener artículos")
    subtotal = sum((linea.importe_original for linea in lineas), Decimal("0.00"))
    total_productos = sum((linea.importe for linea in lineas), Decimal("0.00"))
    total = total_productos + envio
    if total < 0 or envio < 0:
        raise PrecioInvalidoError("Importe negativo")
    return Totales(subtotal=subtotal, descuento=subtotal - total_productos, envio=envio, total=total)


def dinero(valor: Decimal) -> str:
    """Serialización JSON exacta del dinero: texto con dos decimales."""
    return str(redondear(valor))

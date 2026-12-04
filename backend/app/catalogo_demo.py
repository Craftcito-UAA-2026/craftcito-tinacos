"""Catálogo de demostración de Craftcito (materiales hidráulicos).

Datos ficticios para evaluación académica:
- Las marcas son inventadas; no representan fabricantes reales.
- Los precios son de referencia para la demo (MXN), NO cotizaciones oficiales.
- Las existencias iniciales son distintas por zona (norte, centro, sur) e incluyen
  productos abundantes, con pocas unidades y agotados.

Los SKU ``TIN-1100``, ``TIN-750``, ``BOM-05`` y ``ACC-001`` ya existían en la semilla
original: aquí solo se completa su ficha (descripción, marca, imagen y ficha técnica);
nunca se duplican ni se reinician sus existencias.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from decimal import Decimal

CATEGORIAS = (
    "Tinacos",
    "Cisternas",
    "Bombas de agua",
    "Presurizadores",
    "Tuberías PVC y CPVC",
    "Conexiones hidráulicas",
    "Válvulas y llaves de paso",
    "Filtros de agua",
    "Accesorios hidráulicos",
    "Kits de instalación",
)

# Categorías de la semilla original que se consolidan en las nuevas.
CATEGORIAS_ANTERIORES = {"Bombas": "Bombas de agua", "Accesorios": "Accesorios hidráulicos"}

SKU_ORIGINALES = frozenset({"TIN-1100", "TIN-750", "BOM-05", "ACC-001"})


@dataclass(frozen=True)
class ProductoDemo:
    sku: str
    nombre: str
    categoria: str
    marca: str
    precio: Decimal
    descripcion: str
    especificaciones: dict[str, str] = field(hash=False)
    # Existencias iniciales por zona: (norte, centro, sur).
    existencias: tuple[int, int, int] = (0, 0, 0)
    # Ilustración de las variantes generadas: función de dibujo, parámetros y rótulo.
    # Los 48 productos curados usan el dibujo definido por SKU en el generador.
    figura: str | None = None
    figura_args: tuple = field(default=(), hash=False)
    rotulo: str | None = None

    def especificaciones_json(self) -> list[list[str]]:
        """Pares [nombre, valor]: una lista conserva el orden (un objeto JSONB no)."""
        return [[k, v] for k, v in self.especificaciones.items()]

    @property
    def imagen(self) -> str:
        """Ruta del asset de Flutter; una ilustración original por SKU."""
        return f"assets/productos/{self.sku.lower()}.svg"

    def existencias_en(self, zona: str) -> int:
        return self.existencias[("norte", "centro", "sur").index(zona)]


_ACENTOS = {"presion": "presión", "diametro": "diámetro", "cedula": "cédula", "tamano": "tamaño",
            "instalacion": "instalación", "maxima": "máxima", "maximo": "máximo",
            "proteccion": "protección", "produccion": "producción", "retencion": "retención",
            "union": "unión", "conexion": "conexión", "angulo": "ángulo"}


def _etiqueta(clave: str) -> str:
    texto = " ".join(_ACENTOS.get(palabra, palabra) for palabra in clave.split("_"))
    return texto[0].upper() + texto[1:]


def _p(sku, nombre, categoria, marca, precio, existencias, descripcion, **specs) -> ProductoDemo:
    # El orden de las especificaciones es el de lectura (capacidad primero, etc.).
    return ProductoDemo(sku, nombre, categoria, marca, Decimal(precio), descripcion,
                        {_etiqueta(k): v for k, v in specs.items()}, existencias)


PRODUCTOS: tuple[ProductoDemo, ...] = (
    # ---------------------------------------------------------------- Tinacos
    _p("TIN-450", "Tinaco bicapa 450 L", "Tinacos", "AquaRoca", "1649.00", (14, 6, 3),
       "Tinaco compacto de polietileno bicapa para casas pequeñas o azoteas con poco espacio. "
       "Capa interior blanca antibacterial y exterior negra que bloquea la luz para evitar algas.",
       capacidad="450 L", material="Polietileno bicapa", altura="1.10 m", diametro="0.85 m",
       incluye="Tapa con cierre roscado"),
    _p("TIN-600", "Tinaco bicapa 600 L", "Tinacos", "AquaRoca", "1949.00", (9, 11, 0),
       "Tinaco de 600 litros para viviendas de 2 a 3 personas. Superficie lisa que facilita la limpieza "
       "y protección UV para uso a la intemperie.",
       capacidad="600 L", material="Polietileno bicapa", altura="1.22 m", diametro="0.92 m",
       incluye="Tapa con cierre roscado"),
    _p("TIN-750", "Tinaco 750 L", "Tinacos", "AquaRoca", "2199.00", (7, 7, 7),
       "Tinaco de 750 litros, el tamaño más común para casas de 3 a 4 personas. Cuerpo de polietileno "
       "de alta densidad con aditivo antibacterial.",
       capacidad="750 L", material="Polietileno bicapa", altura="1.30 m", diametro="1.00 m",
       incluye="Tapa y multiconector"),
    _p("TIN-1100", "Tinaco 1100 L", "Tinacos", "AquaRoca", "2899.00", (5, 5, 5),
       "Tinaco de 1,100 litros para familias de 4 a 6 personas. Paredes reforzadas y base plana "
       "que distribuye el peso sobre la losa.",
       capacidad="1,100 L", material="Polietileno bicapa", altura="1.45 m", diametro="1.10 m",
       incluye="Tapa, multiconector y flotador"),
    _p("TIN-1200", "Tinaco tricapa 1200 L equipado", "Tinacos", "AquaRoca", "3449.00", (4, 12, 2),
       "Tinaco tricapa con capa intermedia de espuma que mantiene el agua más fresca. Se entrega equipado "
       "con válvula de llenado, filtro de entrada y multiconector.",
       capacidad="1,200 L", material="Polietileno tricapa", altura="1.50 m", diametro="1.12 m",
       incluye="Válvula de llenado, filtro y multiconector"),
    _p("TIN-2500", "Tinaco tricapa 2500 L", "Tinacos", "AquaRoca", "6289.00", (2, 3, 0),
       "Tinaco de gran capacidad para edificios pequeños, comercios o casas con varios baños. "
       "Requiere base firme y nivelada.",
       capacidad="2,500 L", material="Polietileno tricapa", altura="1.75 m", diametro="1.55 m",
       incluye="Tapa de 18 pulg"),
    _p("TIN-5000", "Tinaco industrial 5000 L", "Tinacos", "AquaRoca", "13890.00", (1, 0, 2),
       "Tanque vertical de 5,000 litros para almacenamiento en comercios, escuelas o ranchos. "
       "Se instala sobre plancha de concreto a nivel de piso.",
       capacidad="5,000 L", material="Polietileno rotomoldeado", altura="2.10 m", diametro="1.85 m",
       uso="Comercial y agrícola"),
    # -------------------------------------------------------------- Cisternas
    _p("CIS-1200", "Cisterna compacta 1200 L", "Cisternas", "AquaRoca", "5490.00", (3, 6, 2),
       "Cisterna enterrable lista para instalar, ideal para casas con poco espacio en el patio. "
       "Paredes con nervaduras que resisten la presión del terreno.",
       capacidad="1,200 L", material="Polietileno de alta densidad", altura="1.20 m",
       instalacion="Enterrada", incluye="Tapa de 18 pulg"),
    _p("CIS-2800", "Cisterna 2800 L equipada", "Cisternas", "AquaRoca", "9890.00", (2, 5, 4),
       "Cisterna para vivienda completa, equipada con flotador, válvula de llenado, filtro y pichancha. "
       "Evita filtraciones comunes de las cisternas de concreto.",
       capacidad="2,800 L", material="Polietileno de alta densidad", altura="1.65 m",
       instalacion="Enterrada", incluye="Flotador, filtro y pichancha"),
    _p("CIS-5000", "Cisterna 5000 L", "Cisternas", "AquaRoca", "15900.00", (0, 2, 1),
       "Cisterna de 5,000 litros para conjuntos habitacionales o negocios con alto consumo. "
       "Admite instalación enterrada o semienterrada.",
       capacidad="5,000 L", material="Polietileno de alta densidad", altura="1.95 m",
       instalacion="Enterrada o semienterrada"),
    _p("CIS-10000", "Cisterna horizontal 10000 L", "Cisternas", "AquaRoca", "31500.00", (1, 1, 0),
       "Cisterna horizontal de gran volumen para reserva contra incendio, riego o uso industrial ligero. "
       "Dos registros de acceso para mantenimiento.",
       capacidad="10,000 L", material="Polietileno rotomoldeado", largo="3.60 m",
       instalacion="Superficial o enterrada", registros="2 de 24 pulg"),
    # --------------------------------------------------------- Bombas de agua
    _p("BOM-05", "Bomba de agua 1/2 HP", "Bombas de agua", "HidroBrío", "1599.00", (6, 6, 6),
       "Bomba periférica de 1/2 HP para subir agua de la cisterna al tinaco en casas de uno o dos niveles. "
       "Impulsor de latón y motor con protección térmica.",
       potencia="1/2 HP", tipo="Periférica", voltaje="127 V", altura_maxima="35 m",
       conexion="1 x 1 pulg"),
    _p("BOM-075P", "Bomba periférica 3/4 HP", "Bombas de agua", "HidroBrío", "2189.00", (8, 3, 5),
       "Bomba periférica de 3/4 HP con mayor altura de elevación para casas de tres niveles. "
       "Cuerpo de hierro fundido y sello mecánico de cerámica.",
       potencia="3/4 HP", tipo="Periférica", voltaje="127 V", altura_maxima="45 m",
       caudal_maximo="40 L/min", conexion="1 x 1 pulg"),
    _p("BOM-1C", "Bomba centrífuga 1 HP", "Bombas de agua", "HidroBrío", "3290.00", (4, 9, 2),
       "Bomba centrífuga de 1 HP para mover grandes volúmenes de agua: llenado rápido de tinacos, "
       "riego y trasvase entre cisternas.",
       potencia="1 HP", tipo="Centrífuga", voltaje="127/220 V", altura_maxima="32 m",
       caudal_maximo="120 L/min", conexion="1 1/4 x 1 pulg"),
    _p("BOM-SUM05", "Bomba sumergible 1/2 HP para cisterna", "Bombas de agua", "HidroBrío", "2749.00",
       (0, 4, 3),
       "Bomba sumergible de acero inoxidable que trabaja dentro de la cisterna, sin ruido y sin necesidad "
       "de cebado. Incluye interruptor de flotador.",
       potencia="1/2 HP", tipo="Sumergible", voltaje="127 V", altura_maxima="28 m",
       material="Acero inoxidable", incluye="Flotador eléctrico y 10 m de cable"),
    _p("BOM-POZO1", "Bomba para pozo 4 pulg 1 HP", "Bombas de agua", "HidroBrío", "7850.00", (2, 0, 1),
       "Bomba sumergible multietapas para pozo profundo de 4 pulgadas. Pensada para ranchos, huertas "
       "y viviendas sin red municipal.",
       potencia="1 HP", tipo="Sumergible multietapas", voltaje="220 V", altura_maxima="85 m",
       diametro="4 pulg", etapas="13"),
    # --------------------------------------------------------- Presurizadores
    _p("PRE-24", "Presurizador 1/2 HP con tanque 24 L", "Presurizadores", "HidroBrío", "4990.00",
       (5, 7, 1),
       "Equipo presurizador para dar presión constante a regaderas y calentadores. Tanque hidroneumático "
       "de 24 litros que reduce los arranques de la bomba.",
       potencia="1/2 HP", tanque="24 L", presion_de_trabajo="20–40 psi", voltaje="127 V",
       servicios="Hasta 2 baños"),
    _p("PRE-VV1", "Presurizador de velocidad variable 1 HP", "Presurizadores", "HidroBrío", "12900.00",
       (1, 3, 0),
       "Presurizador inteligente con variador de frecuencia: ajusta la velocidad del motor a la demanda "
       "y mantiene la presión estable con varias salidas abiertas.",
       potencia="1 HP", control="Variador de frecuencia", presion_de_trabajo="Ajustable 15–60 psi",
       voltaje="127 V", servicios="Hasta 4 baños"),
    _p("PRE-CTL", "Controlador automático de presión", "Presurizadores", "HidroBrío", "1389.00",
       (12, 15, 9),
       "Control electrónico que enciende la bomba al abrir una llave y la apaga al cerrarla. "
       "Protege contra trabajo en seco y sustituye al presostato tradicional.",
       presion_de_arranque="1.5 bar", conexion="1 pulg macho", voltaje="127/220 V",
       proteccion="Contra marcha en seco"),
    _p("PRE-HN50", "Tanque hidroneumático 50 L", "Presurizadores", "HidroBrío", "2449.00", (3, 0, 4),
       "Tanque precargado con membrana intercambiable que almacena agua a presión y prolonga la vida "
       "de la bomba al reducir sus ciclos de encendido.",
       capacidad="50 L", precarga="1.5 bar", presion_maxima="8 bar", conexion="1 pulg",
       membrana="Intercambiable"),
    # ---------------------------------------------------- Tuberías PVC y CPVC
    _p("TUB-PVC12", "Tubo PVC hidráulico 1/2 pulg, 6 m", "Tuberías PVC y CPVC", "Tubonorte", "89.00",
       (60, 85, 40),
       "Tramo de tubo PVC hidráulico para agua fría a presión en instalaciones domésticas. "
       "Unión por cementado.",
       diametro="1/2 pulg", cedula="40", largo="6 m", presion_maxima="21 kg/cm²", uso="Agua fría"),
    _p("TUB-PVC34", "Tubo PVC hidráulico 3/4 pulg, 6 m", "Tuberías PVC y CPVC", "Tubonorte", "129.00",
       (45, 70, 30),
       "Tubo PVC de 3/4 de pulgada para líneas de alimentación principal desde el tinaco. "
       "Ligero y resistente a la corrosión.",
       diametro="3/4 pulg", cedula="40", largo="6 m", presion_maxima="17 kg/cm²", uso="Agua fría"),
    _p("TUB-PVC1", "Tubo PVC hidráulico 1 pulg, 6 m", "Tuberías PVC y CPVC", "Tubonorte", "189.00",
       (25, 4, 18),
       "Tubo PVC de 1 pulgada para la toma general, succión de bombas y bajadas de tinaco.",
       diametro="1 pulg", cedula="40", largo="6 m", presion_maxima="15 kg/cm²", uso="Agua fría"),
    _p("TUB-SAN4", "Tubo PVC sanitario 4 pulg, 6 m", "Tuberías PVC y CPVC", "Tubonorte", "459.00",
       (12, 20, 0),
       "Tubo PVC sanitario para drenaje de baños y cocinas. Interior liso que evita acumulación "
       "de residuos.",
       diametro="4 pulg", largo="6 m", uso="Drenaje sin presión", union="Cementar"),
    _p("TUB-CP12", "Tubo CPVC 1/2 pulg, 3 m", "Tuberías PVC y CPVC", "Tubonorte", "109.00",
       (30, 40, 22),
       "Tubo CPVC para agua caliente y fría. Soporta la temperatura de salida de calentadores "
       "y no requiere soldadura con flama.",
       diametro="1/2 pulg", largo="3 m", temperatura_maxima="82 °C", uso="Agua caliente y fría"),
    _p("TUB-CP34", "Tubo CPVC 3/4 pulg, 3 m", "Tuberías PVC y CPVC", "Tubonorte", "189.00",
       (2, 18, 9),
       "Tubo CPVC de 3/4 de pulgada para la línea principal de agua caliente desde el calentador.",
       diametro="3/4 pulg", largo="3 m", temperatura_maxima="82 °C", uso="Agua caliente y fría"),
    # -------------------------------------------------- Conexiones hidráulicas
    _p("CON-CD12", "Codo 90° PVC 1/2 pulg (10 piezas)", "Conexiones hidráulicas", "Tubonorte", "59.00",
       (80, 120, 60),
       "Paquete de codos de 90 grados para cambios de dirección en tubería PVC hidráulica.",
       diametro="1/2 pulg", angulo="90°", material="PVC", piezas="10", union="Cementar"),
    _p("CON-TE34", "Tee PVC 3/4 pulg (5 piezas)", "Conexiones hidráulicas", "Tubonorte", "69.00",
       (40, 55, 3),
       "Tees para derivar la línea principal hacia baños, cocina o lavadero.",
       diametro="3/4 pulg", material="PVC", piezas="5", union="Cementar"),
    _p("CON-TU1", "Tuerca unión PVC 1 pulg", "Conexiones hidráulicas", "Tubonorte", "79.00",
       (22, 30, 15),
       "Unión desmontable que permite retirar bombas, filtros o válvulas sin cortar la tubería.",
       diametro="1 pulg", material="PVC", empaque="EPDM", union="Cementar"),
    _p("CON-CP12", "Codo 90° CPVC 1/2 pulg (10 piezas)", "Conexiones hidráulicas", "Tubonorte", "89.00",
       (35, 0, 25),
       "Codos CPVC para instalaciones de agua caliente; se unen con cemento para CPVC.",
       diametro="1/2 pulg", angulo="90°", material="CPVC", piezas="10", temperatura_maxima="82 °C"),
    _p("CON-AM34", "Adaptador macho PVC 3/4 pulg (5 piezas)", "Conexiones hidráulicas", "Tubonorte",
       "55.00", (50, 65, 38),
       "Adaptadores para pasar de tubería cementada a rosca macho: conexión a llaves, tinacos y bombas.",
       diametro="3/4 pulg", rosca="NPT macho", material="PVC", piezas="5"),
    # ----------------------------------------------- Válvulas y llaves de paso
    _p("VAL-ES12", "Válvula de esfera PVC 1/2 pulg", "Válvulas y llaves de paso", "Válvex", "79.00",
       (40, 52, 28),
       "Llave de paso de cuarto de vuelta para cortar el agua en baños, cocina o lavadero.",
       diametro="1/2 pulg", material="PVC", accionamiento="Palanca 1/4 de vuelta", union="Cementar"),
    _p("VAL-ES1L", "Válvula de esfera de latón 1 pulg", "Válvulas y llaves de paso", "Válvex", "349.00",
       (10, 14, 6),
       "Válvula de esfera de latón forjado con paso completo para la toma general o la salida de "
       "la bomba.",
       diametro="1 pulg", material="Latón forjado", presion_maxima="600 psi", rosca="NPT hembra"),
    _p("VAL-CH1", "Válvula check columpio 1 pulg", "Válvulas y llaves de paso", "Válvex", "389.00",
       (7, 2, 11),
       "Válvula de retención que impide el regreso del agua a la cisterna cuando la bomba se apaga.",
       diametro="1 pulg", material="Bronce", tipo="Columpio", rosca="NPT hembra"),
    _p("VAL-AN12", "Llave angular 1/2 x 3/8 pulg", "Válvulas y llaves de paso", "Válvex", "129.00",
       (25, 33, 0),
       "Llave de control para alimentar lavabos y sanitarios; permite cerrar un solo mueble sin "
       "cortar el agua de toda la casa.",
       entrada="1/2 pulg", salida="3/8 pulg compresión", material="Latón cromado"),
    _p("VAL-CO34", "Válvula de compuerta de bronce 3/4 pulg", "Válvulas y llaves de paso", "Válvex",
       "299.00", (5, 9, 4),
       "Válvula de compuerta con volante para líneas que se abren o cierran poco, como la alimentación "
       "del tinaco.",
       diametro="3/4 pulg", material="Bronce", accionamiento="Volante", rosca="NPT hembra"),
    # --------------------------------------------------------- Filtros de agua
    _p("FIL-SED10", "Filtro de sedimentos 10 pulg con portafiltro", "Filtros de agua", "PuraGota",
       "549.00", (9, 16, 7),
       "Portafiltro transparente con cartucho de polipropileno que retiene arena, óxido y partículas "
       "antes de que lleguen a llaves y calentadores.",
       cartucho="Polipropileno 5 micras", tamano="10 pulg", conexion="3/4 pulg",
       cambio_sugerido="Cada 3 a 6 meses"),
    _p("FIL-CAR10", "Cartucho de carbón activado 10 pulg", "Filtros de agua", "PuraGota", "189.00",
       (20, 3, 14),
       "Cartucho de repuesto que reduce cloro, olores y sabores del agua de la red.",
       material="Carbón activado de coco", tamano="10 pulg", retencion="10 micras",
       cambio_sugerido="Cada 6 meses"),
    _p("FIL-ENT", "Filtro de entrada para tinaco", "Filtros de agua", "PuraGota", "259.00",
       (15, 21, 10),
       "Filtro de malla lavable que se instala en la entrada del tinaco para detener arena y basura "
       "de la red municipal.",
       malla="Acero inoxidable", conexion="3/4 pulg", mantenimiento="Lavable"),
    _p("FIL-RO5", "Sistema de ósmosis inversa 5 etapas", "Filtros de agua", "PuraGota", "4690.00",
       (0, 2, 1),
       "Equipo bajo tarja que purifica el agua para beber mediante cinco etapas, incluida membrana de "
       "ósmosis inversa. Incluye llave cuello de ganso.",
       etapas="5", produccion="190 L/día", tanque="12 L", incluye="Llave cuello de ganso"),
    # -------------------------------------------------- Accesorios hidráulicos
    _p("ACC-001", "Flotador universal", "Accesorios hidráulicos", "Válvex", "179.00", (12, 12, 12),
       "Flotador con válvula de llenado que corta la entrada de agua cuando el tinaco o la cisterna "
       "se llena.",
       conexion="1/2 pulg", material="Polipropileno", uso="Tinaco y cisterna"),
    _p("ACC-TEF", "Cinta teflón 3/4 pulg x 10 m (3 piezas)", "Accesorios hidráulicos", "Selloflex",
       "35.00", (150, 200, 90),
       "Cinta de PTFE para sellar conexiones roscadas de agua fría y caliente.",
       ancho="3/4 pulg", largo="10 m por rollo", piezas="3", material="PTFE"),
    _p("ACC-CEM", "Cemento para PVC 250 ml", "Accesorios hidráulicos", "Selloflex", "129.00",
       (30, 44, 4),
       "Cemento solvente de secado rápido para unir tubería y conexiones de PVC hidráulico.",
       contenido="250 ml", uso="PVC hidráulico y sanitario", secado="15 minutos al tacto"),
    _p("ACC-FLX40", "Manguera flexible 1/2 pulg, 40 cm", "Accesorios hidráulicos", "Selloflex",
       "89.00", (36, 48, 25),
       "Manguera de acero inoxidable trenzado para conectar lavabos, tarjas y calentadores.",
       largo="40 cm", conexion="1/2 pulg hembra", material="Acero inoxidable trenzado",
       temperatura_maxima="90 °C"),
    _p("ACC-MULTI", "Multiconector para tinaco", "Accesorios hidráulicos", "AquaRoca", "349.00",
       (11, 0, 8),
       "Conector de salida con válvula de esfera y jarro de aire para la bajada del tinaco.",
       salida="3/4 pulg", material="Polipropileno", incluye="Válvula y jarro de aire"),
    # ------------------------------------------------------ Kits de instalación
    _p("KIT-TIN", "Kit de instalación para tinaco", "Kits de instalación", "Craftcito Pro", "699.00",
       (6, 10, 3),
       "Todo lo necesario para conectar un tinaco nuevo: multiconector, flotador, tuercas unión "
       "y cinta teflón.",
       piezas="8", diametro="3/4 pulg", compatible="Tinacos de 450 a 2,500 L"),
    _p("KIT-CIS", "Kit de equipamiento para cisterna", "Kits de instalación", "Craftcito Pro",
       "1289.00", (4, 2, 0),
       "Flotador, válvula de llenado, pichancha y electronivel para automatizar el bombeo desde la "
       "cisterna.",
       piezas="6", diametro="1 pulg", incluye="Electronivel con 10 m de cable"),
    _p("KIT-PRE", "Kit de conexión para presurizador", "Kits de instalación", "Craftcito Pro",
       "889.00", (3, 5, 2),
       "Manómetro, tuercas unión, válvulas de esfera y mangueras para instalar un presurizador sin "
       "cortes adicionales.",
       piezas="7", diametro="1 pulg", incluye="Manómetro 0–100 psi"),
)


# Material de los curados que no lo indicaban (ficha completa en las 1,000 referencias).
_MATERIAL_CURADOS = {'BOM-05': 'Cuerpo de hierro, impulsor de latón',
    'BOM-075P': 'Cuerpo de hierro, impulsor de latón',
    'BOM-1C': 'Cuerpo de hierro fundido',
    'BOM-POZO1': 'Acero inoxidable',
    'PRE-24': 'Bomba de hierro, tanque de acero',
    'PRE-VV1': 'Acero inoxidable',
    'PRE-CTL': 'Policarbonato y latón',
    'PRE-HN50': 'Acero al carbono con membrana EPDM',
    'TUB-PVC12': 'PVC',
    'TUB-PVC34': 'PVC',
    'TUB-PVC1': 'PVC',
    'TUB-SAN4': 'PVC sanitario',
    'TUB-CP12': 'CPVC',
    'TUB-CP34': 'CPVC',
    'FIL-SED10': 'Polipropileno',
    'FIL-ENT': 'Acero inoxidable y polipropileno',
    'FIL-RO5': 'Polipropileno y membrana TFC',
    'ACC-CEM': 'Solvente para PVC',
    'KIT-TIN': 'PVC y polipropileno',
    'KIT-CIS': 'PVC y latón',
    'KIT-PRE': 'Latón y PVC'}


def _con_material(p: ProductoDemo) -> ProductoDemo:
    if "Material" in p.especificaciones or p.sku not in _MATERIAL_CURADOS:
        return p
    from dataclasses import replace
    return replace(p, especificaciones={**p.especificaciones, "Material": _MATERIAL_CURADOS[p.sku]})


# 48 productos curados a mano (incluyen los 4 de la semilla original).
PRODUCTOS_CURADOS: tuple[ProductoDemo, ...] = tuple(_con_material(p) for p in PRODUCTOS)

# 952 variantes comerciales generadas de forma determinista → 1,000 productos en total.
from app.catalogo_variantes import OBJETIVO, generar_variantes  # noqa: E402

PRODUCTOS = PRODUCTOS_CURADOS + generar_variantes(ProductoDemo, PRODUCTOS_CURADOS)
TOTAL_PRODUCTOS = 1000


def _validar() -> None:
    if len(PRODUCTOS) != TOTAL_PRODUCTOS:
        raise ValueError(f"El catálogo debe tener {TOTAL_PRODUCTOS} productos y tiene {len(PRODUCTOS)}")
    por_categoria = {c: sum(1 for p in PRODUCTOS if p.categoria == c) for c in CATEGORIAS}
    if por_categoria != OBJETIVO:
        raise ValueError(f"Distribución por categoría inesperada: {por_categoria}")
    nombres = [p.nombre.lower() for p in PRODUCTOS]
    if len(nombres) != len(set(nombres)):
        raise ValueError("Nombre de producto duplicado en el catálogo de demostración")
    skus = [p.sku for p in PRODUCTOS]
    if len(skus) != len(set(skus)):
        raise ValueError("SKU duplicado en el catálogo de demostración")
    if {p.categoria for p in PRODUCTOS} != set(CATEGORIAS):
        raise ValueError("Hay categorías sin productos o productos sin categoría válida")
    if not all(p.precio > 0 and min(p.existencias) >= 0 for p in PRODUCTOS):
        raise ValueError("Precio o existencias inválidos en el catálogo de demostración")


_validar()

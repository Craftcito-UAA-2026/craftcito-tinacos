# Propuesta y alcance del proyecto integrador — Craftcito

**Equipo 05 · Universidad Autónoma de Aguascalientes · 11 de noviembre de 2026**  
**Proyecto:** Sistema de venta y distribución de tinacos y productos hidráulicos.  
**Integrantes:** Luis Noé Carreto Gómez, Salvador Amézquita Aguiñaga, Omar Ali Hernández Montes y Uriel Octavio Rodea Esquivel.

> Estado: propuesta académica. Las decisiones técnicas son candidatas sujetas a revisión humana; el proyecto completo no se declara implementado.

## 1. Contexto, problema y público

Se representa una distribuidora hipotética de tinacos, bombas y accesorios hidráulicos en Aguascalientes. En el escenario supuesto, un negocio utiliza hojas de cálculo, mensajes y llamadas para gestionar catálogo, existencias, pedidos y reparto. La información dispersa puede ocasionar duplicidad de registros, desconocimiento de existencias, dificultades de entrega y ausencia de estadísticas para tomar decisiones.

El público objetivo incluye compradores particulares, personal de ventas y almacén y administradores de pequeñas distribuidoras. Las personas repartidoras serán **ficticias** en el prototipo.

**Caso de integridad de referencia:** dos clientes intentan comprar simultáneamente el último tinaco. El resultado correcto será una sola venta confirmada, inventario final cero y ninguna cantidad negativa. Se validará con transacciones y pruebas concurrentes.

## 2. Objetivo y alcance

Construir un sistema multiplataforma en Flutter para Android, navegador y escritorio nativo Windows/Linux, conectado a una API Python/FastAPI y almacenamiento PostgreSQL/MongoDB, que administre productos, inventario por sucursal, clientes, pedidos y entregas simuladas.

Se incluyen catálogo, autenticación por roles, pedidos, pagos **simulados**, reportes y mapa de seguimiento ficticio desde la vista del cliente. No se incluyen cobros bancarios reales, GPS físico, repartidores reales ni servicio comercial en producción.

### Tipos de usuario

- **Cliente:** consultar catálogo, registrar pedido y visualizar entrega simulada.
- **Administrador:** gestionar usuarios, catálogo, sucursales, inventario, pedidos e indicadores.
- **Operador de almacén:** preparar pedidos y confirmar recolección.
- **Repartidor ficticio:** entidad que recibe una asignación simulada; sin sesión propia en esta primera versión.
- **Motor de simulación:** servicio automatizado que genera los eventos y las coordenadas ficticias del recorrido; no es un usuario humano.

## 3. Modelo de datos preliminar

Entidades principales con claves propuestas:

| Entidad | Claves / relación relevante |
| --- | --- |
| zona | PK zona_id |
| sucursal | PK sucursal_id; FK zona_id |
| categoria | PK categoria_id |
| producto | PK producto_id; FK categoria_id |
| usuario, rol, usuario_rol | PK propias; usuario_rol vincula cuentas y roles |
| cliente, direccion_cliente | PK propias; FKs usuario_id y cliente_id |
| inventario_sucursal | PK (zona_id, sucursal_id, producto_id); existencias |
| pedido | PK (zona_id, pedido_id); FKs cliente_id y sucursal_id; estado |
| detalle_pedido | FK (zona_id, pedido_id) y producto_id |
| entrega | FK (zona_id, pedido_id); FK repartidor_id opcional |
| repartidor | PK repartidor_id; identidad ficticia |
| pago | PK pago_id; referencia a pedido; operación simulada |
| movimientos_inventario, historial_estados_pedido | Auditoría y trazabilidad de cambios |

Relaciones: categoría 1:N productos; zona 1:N sucursales; sucursal 1:N inventarios; cliente 1:N pedidos; pedido 1:N detalles; pedido 1:0..1 entrega; repartidor 1:N entregas simuladas. Para relaciones entre nodos habrá restricciones adicionales a validar en la API, y las FKs locales se conservarán dentro de cada fragmento.

## 4. Consultas, fragmentación y nodos

**Hipótesis de consultas predominantes:** inventario por sucursal y producto; pedidos pendientes por zona/estado/fecha; confirmaciones de pedido; historial por cliente; análisis de ventas por zona y periodo. Son supuestos a comprobar con carga sintética, no métricas reales.

**Criterio candidato:** fragmentación horizontal por zona de surtido; para el prototipo se supone una sucursal ficticia por zona. Se fragmentan pedidos, detalles, inventario, movimientos y entregas por zona. El catálogo podrá replicarse por completo según las necesidades de lectura.

| Fragmento | Primario propuesto | Réplica propuesta |
| --- | --- | --- |
| Norte | pg_norte_pri | pg_norte_rep |
| Centro | pg_centro_pri | pg_centro_rep |
| Sur | pg_sur_pri | pg_sur_rep |

Se propone un **directorio de fragmentos** con zona_id, sucursal_id, predicado de partición, nodo primario, endpoint de lectura, estado y versión del esquema. La API elegirá el fragmento con base en la zona de la sucursal que surtirá el pedido.

### Alternativas y postura CAP

La alternativa preferida en estudio son seis instancias de datos: un primario y una réplica por cada zona. Otra alternativa más simple es un primario y dos réplicas con particiones lógicas, aunque la fragmentación no estaría distribuida físicamente.

Ante particiones de red para ventas e inventario, se prioriza preservar consistencia, aceptando pérdida temporal de disponibilidad de escrituras cuando no exista un primario válido. Se estudiará replicación síncrona y coordinación con quórum para evitar dos primarios simultáneos. **PostgreSQL por sí solo y seis contenedores no bastan para una promoción automática segura:** se necesita mecanismo de coordinación adicional y pruebas.

La confirmación y el descuento se ejecutarán una sola vez dentro de una transacción. Un procedimiento/trigger de negocio y la API no deben duplicar el descuento. Se probará commit, rollback, concurrencia y caída de nodo.

## 5. MongoDB y analítica

MongoDB se propone como almacén documental de eventos e historial de pedidos y entregas simuladas, no como fuente de verdad del inventario. **Shard key candidata:** `{ pedido_id: "hashed" }` para localizar eventos por pedido. A cambio, los informes por zona/fecha probablemente requerirán agregaciones cruzadas entre shards. La selección debe verificarse con volumen y patrones de consulta.

Tres indicadores: ventas/unidades por producto, pedidos por zona y duración media de entregas ficticias. Python usará pandas y Matplotlib con datos sintéticos.

## 6. Plataforma y servicios

- **Flutter Android:** catálogo, pedido y vista del mapa; persistencia local y uso de recurso propio del dispositivo según requisitos finales.
- **Flutter web:** catálogo y administración adaptados a navegador, HTTPS y CORS restringido.
- **Flutter escritorio:** administración e inventarios con diseño de tablas; aplicación nativa.
- **FastAPI:** endpoints de autenticación, productos, inventario, pedidos, entregas y reportes; respuestas JSON, validación y control de permisos.
- **Bases de datos:** PostgreSQL transaccional con DB-API; MongoDB con PyMongo para eventos/analítica.

Los tres clientes se conectan a la API, nunca directamente a las bases de datos. Se documentarán OpenAPI y pruebas.

## 7. Extra: seguimiento simulado de entregas

La vista inicial será la del **cliente**. El pedido comienza sin repartidor asignado; un servicio ficticio emite la notificación de asignación y aceptación; un vehículo animado recorre las calles hacia el almacén, recoge el tinaco y continúa al domicilio, con paradas en semáforos (no en cada esquina), estados y finalización.

Existe un **prototipo HTML independiente** de esta idea. Aún no está integrado a Flutter o a la API. No se presentará como GPS en vivo real.

## 8. Riesgos preliminares CIA

| Riesgo | Atributo CIA | Control propuesto |
| --- | --- | --- |
| Exposición de datos de clientes | Confidencialidad | Autenticación, privilegios mínimos, seudonimización |
| Doble venta / inventario negativo | Integridad | Transacciones, restricciones, prueba concurrente |
| Caída o partición de nodo | Disponibilidad e integridad | Réplicas, coordinación, respaldos y pruebas |
| Filtración de credenciales | Confidencialidad | Variables de entorno y secretos fuera de Git |
| Inyección SQL/NoSQL | Confidencialidad e integridad | Parámetros y validaciones; pruebas propias |
| Intercepción en red | Confidencialidad | HTTPS/TLS, SSH y acceso controlado |
| Cliente accede a pedido ajeno | Confidencialidad | Autorización por titularidad |

Los controles aún deben implementarse y verificarse.

## 9. Planeación y responsabilidades candidatas

| Persona | Componente principal propuesto |
| --- | --- |
| Luis Noé Carreto Gómez | Python/FastAPI, transacciones y MongoDB; responsable principal de seguridad de API y co-supervisor general |
| Salvador Amézquita Aguiñaga | PostgreSQL, fragmentación y replicación; responsable principal de seguridad de nodos y co-supervisor general |
| Omar Ali Hernández Montes | Flutter multiplataforma y seguimiento simulado |
| Uriel Octavio Rodea Esquivel | Pruebas e integración técnica fuera de Ciberseguridad (componente por confirmar con el equipo) |

Luis Noé y Salvador supervisarán todos los puntos técnicos y sus evidencias en las cuatro materias. El componente de Seguridad corresponde a ambos; Uriel no tiene responsabilidades asignadas en Ciberseguridad. El reparto de trabajo necesita aprobación de los integrantes y evidencias en GitHub. Se estimó un techo de referencia de **$2,500 MXN** para pruebas e imprevistos, no un gasto confirmado.

**Fechas del proyecto:** 11 nov (primera: propuesta y alcance); 18 nov (segunda: estructura); 27 nov (tercera: integración); 4 dic (final).

## 10. GitHub y uso responsable de IA

- Organización: `Craftcito-UAA-2026`.
- Repositorio: https://github.com/Craftcito-UAA-2026/craftcito-tinacos
- Se crearon **14 Issues #1–#14** con criterios de aceptación y propuestas de responsables. Las asignaciones definitivas aún deben confirmarse.
- Las cuentas docentes deben tener permiso **Admin** sobre el repositorio, con invitaciones aceptadas.
- Se declara uso previsto de ChatGPT y Claude. La IA apoya; la revisión, decisión, pruebas y defensa son del equipo.
- La carta individual con leyenda «AUTORIZADO Y ENTERADO» debe ratificarse y firmarse por cada integrante. La leyenda sola no equivale a firma.

**Evidencias materiales:** documento Word/PDF entregable, propuestas de diagramas y bosquejos, Issues y PR de documentación. **No** se declara que la replicación, la app multiplataforma o la seguridad avanzada estén funcionando aún.

### Referencia

Lineamientos del Proyecto Integrador UAA, versión 5, agosto–diciembre de 2026; observaciones específicas del Equipo 05 para Ingeniería de Datos I y Programación Python.
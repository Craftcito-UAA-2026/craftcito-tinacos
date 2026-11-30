# Modelo entidad-relación (Issue #2)

> Fuente de verdad: [`database/001_schema.sql`](../../database/001_schema.sql). El mismo
> esquema existe en los tres fragmentos (norte, centro y sur). **[EQUIPO]** aprobar.

## Diagrama

```mermaid
erDiagram
    CATEGORIAS ||--o{ PRODUCTOS : clasifica
    PRODUCTOS ||--o{ INVENTARIO_SUCURSAL : "se almacena en"
    SUCURSALES ||--o{ INVENTARIO_SUCURSAL : contiene
    SUCURSALES ||--o{ PEDIDOS : surte
    USUARIOS ||..o{ PEDIDOS : "realiza (FK lógica, nodo centro)"
    PEDIDOS ||--|{ DETALLE_PEDIDO : contiene
    PRODUCTOS ||--o{ DETALLE_PEDIDO : "se vende en"
    PEDIDOS ||--|| ENTREGAS : tiene
    REPARTIDORES |o--o{ ENTREGAS : "atiende (ficticio)"
    PEDIDOS ||--|| PAGOS_SIMULADOS : registra
    PEDIDOS ||--o{ MOVIMIENTOS_INVENTARIO : ocasiona
    SUCURSALES ||--o{ MOVIMIENTOS_INVENTARIO : afecta
    PRODUCTOS ||--o{ MOVIMIENTOS_INVENTARIO : afecta

    CATEGORIAS { int id PK
                 text nombre UK }
    PRODUCTOS { int id PK
                text sku UK
                int categoria_id FK
                text nombre
                numeric precio "CHECK >= 0"
                bool activo }
    SUCURSALES { int id PK
                 text nombre UK
                 text zona "norte|centro|sur" }
    INVENTARIO_SUCURSAL { int sucursal_id PK,FK
                          int producto_id PK,FK
                          int existencias "CHECK >= 0" }
    USUARIOS { bigint id PK
               text email UK
               text nombre
               text password_hash "Argon2"
               text rol "cliente|repartidor|operador|admin"
               timestamptz creado_en }
    PEDIDOS { bigint id PK
              bigint cliente_usuario_id "FK lógica"
              int sucursal_id FK
              text zona
              text estado "confirmado|cancelado|entregado"
              numeric total "CHECK >= 0"
              timestamptz creado_en }
    DETALLE_PEDIDO { bigint id PK
                     bigint pedido_id FK
                     int producto_id FK
                     int cantidad "CHECK > 0"
                     numeric precio_unitario }
    ENTREGAS { bigint pedido_id PK,FK
               int repartidor_id FK
               bigint repartidor_usuario_id "FK lógica"
               text estado
               text evidencia_archivo "cifrado AES-GCM"
               timestamptz actualizado_en }
    REPARTIDORES { int id PK
                   text alias UK
                   bool ficticio "CHECK = TRUE" }
    PAGOS_SIMULADOS { bigint pedido_id PK,FK
                      text estado "aprobado_simulado|rechazado_simulado" }
    MOVIMIENTOS_INVENTARIO { bigint id PK
                             int sucursal_id FK
                             int producto_id FK
                             bigint pedido_id FK
                             int variacion
                             timestamptz creado_en }
```

`EVENTOS_OUTBOX` (id, tipo, payload JSONB, creado_en, enviado_en) es una tabla técnica sin
relaciones: guarda los eventos de venta que después se copian a MongoDB.

## Cardinalidades clave

| Relación | Cardinalidad | Motivo |
|---|---|---|
| Pedido → Detalle | 1 a 1..N | Un pedido sin líneas no tiene sentido |
| Pedido → Entrega | 1 a 1 | `entregas.pedido_id` es PK y FK; se crea en la misma transacción que el pedido |
| Pedido → Pago simulado | 1 a 1 | Igual que entrega |
| Repartidor → Entrega | 0..1 a N | Una entrega nace `sin_asignar` |
| Sucursal × Producto → Inventario | N a M | La tabla puente tiene PK compuesta `(sucursal_id, producto_id)` |

## Integridad referencial

- **FK reales** dentro de cada fragmento: pedidos → sucursales, detalle → pedidos/productos, entregas/pagos → pedidos (con `ON DELETE CASCADE`), inventario → sucursales/productos.
- **FK lógicas** entre fragmentos: `pedidos.cliente_usuario_id` y `entregas.repartidor_usuario_id` apuntan a `usuarios` del nodo **centro**. PostgreSQL no puede validar una FK entre bases distintas, así que la API la garantiza: el id siempre sale del JWT verificado y nunca del cuerpo de la petición.
- **CHECK** de dominio: existencias ≥ 0, precio ≥ 0, cantidad > 0, zona y estados en listas cerradas, y repartidor siempre ficticio.
- El **trigger** `trg_descuento_inventario` descuenta existencias al insertar cada línea; si no alcanza, lanza excepción y toda la transacción se revierte.

## Normalización preliminar

- **1FN:** todos los atributos son atómicos y cada tabla tiene PK.
- **2FN:** en `inventario_sucursal` (PK compuesta) `existencias` depende de la clave completa.
- **3FN:** la categoría está en su propia tabla y la zona pertenece a la sucursal.

Desnormalizaciones conscientes:

| Atributo | Por qué se repite |
|---|---|
| `pedidos.zona` | Duplica la zona de la sucursal para que los reportes por zona no necesiten JOIN. Un CHECK la mantiene dentro del dominio. |
| `pedidos.total` | Se guarda calculado para que el historial sea inmutable aunque cambien los precios. |
| `detalle_pedido.precio_unitario` | Conserva el precio del momento de la venta. |

## De las 28 tablas exploratorias al modelo actual

El prototipo inicial tenía 28 tablas exploratorias. **No se consideran definitivas.** El
modelo se redujo a las 12 tablas que usa la operación real (11 de negocio más el
outbox). **[EQUIPO]** Registrar qué tablas exploratorias se descartaron y por qué.

## Criterios de aceptación del Issue

- [x] Diagrama ER legible
- [x] Lista breve de atributos y PK/FK
- [x] Integridad referencial y normalización preliminar justificadas

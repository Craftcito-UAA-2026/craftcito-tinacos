# Consultas, fragmentación y directorio de datos (Issue #3)

> **[EQUIPO]** aprobar la regla de fragmentación. Fragmentar (partir datos) no es lo
> mismo que replicar (copiar datos). Aquí solo se trata la fragmentación; la replicación
> está en [04_NODOS_REPLICACION_CAP.md](04_NODOS_REPLICACION_CAP.md).

## Patrones de lectura y escritura

Tomados de las rutas reales de `backend/app/main.py` y `roles.py`:

| Operación | Ruta | Tipo | Frecuencia | Datos que toca |
|---|---|---|---|---|
| Ver catálogo por zona | `GET /v1/products?zona=` | Lectura | Muy alta | productos + inventario de **una** zona |
| Ver categorías | `GET /v1/categories?zona=` | Lectura | Alta | categorías + productos de una zona |
| Iniciar sesión / registrarse | `POST /v1/auth/*` | Lectura/escritura | Media | `usuarios` en **centro** |
| Confirmar compra | `POST /v1/orders` | Escritura transaccional | Media | pedido, detalle, inventario, entrega, pago y outbox de **una** zona |
| Mis pedidos | `GET /v1/orders/me` | Lectura | Media | pedidos del cliente en las **tres** zonas |
| Seguimiento | `GET /v1/orders/{zona}/{id}/tracking` | Lectura | Alta mientras hay entrega | entrega de una zona |
| Ajustar inventario | `POST /v1/inventory/adjust` | Escritura | Baja | inventario de una zona |
| Métricas de administración | `GET /v1/admin/metrics` | Lectura | Baja | las tres zonas |

**Conclusión.** Casi todo lo que se escribe (pedido e inventario) se lee y se escribe
**dentro de una sola zona**. Lo que cruza zonas es poco frecuente y solo de lectura
(historial del cliente y métricas).

## Regla de fragmentación

**Fragmentación horizontal por zona**: cada fila va al nodo de la zona de su sucursal.

| Tabla | Tipo | Regla |
|---|---|---|
| `sucursales` | Horizontal | `zona = 'norte' \| 'centro' \| 'sur'` |
| `inventario_sucursal` | Horizontal derivada | Sigue a su sucursal |
| `pedidos` | Horizontal | `pedidos.zona` = zona de la sucursal que surte |
| `detalle_pedido`, `entregas`, `pagos_simulados`, `movimientos_inventario`, `eventos_outbox` | Horizontal derivada | Siguen a su pedido |
| `productos`, `categorias` | **Copiada** en los tres nodos | Catálogo pequeño y de lectura; se siembra igual en cada nodo |
| `usuarios` | **Centralizada** en centro | Un solo lugar para la identidad evita cuentas duplicadas |

**Asignación por zona.** El cliente elige la zona (o la sucursal) en la app. La API usa
esa zona para elegir el nodo. Un pedido nunca mezcla sucursales de zonas distintas, así
que la transacción siempre es **local a un nodo** y no hace falta un commit distribuido
(2PC).

**Identificador global.** Cada nodo genera sus propios ids, así que el pedido 15 de norte
y el 15 de sur son distintos. El identificador completo es **(zona, id)**, y por eso las
rutas son `/v1/orders/{zona}/{id}/...`.

## Directorio de fragmentos (preliminar)

El directorio vive en `backend/app/config.py` y se configura con variables de entorno:

| Zona | Nodo | Variables | Puerto local por omisión | Contenido extra |
|---|---|---|---|---|
| norte | `pg_norte` | `DB_NORTE_HOST`, `DB_NORTE_PORT` | 5433 | — |
| centro | `pg_centro` | `DB_CENTRO_HOST`, `DB_CENTRO_PORT` | 5434 | autoridad de `usuarios` |
| sur | `pg_sur` | `DB_SUR_HOST`, `DB_SUR_PORT` | 5435 | — |

`dsn(zona)` rechaza cualquier zona fuera de la lista (`ValueError`), así que una zona mal
escrita nunca llega a un nodo equivocado.

Con replicación, el árbitro publica cuál es el primario vigente en
`primario_actual.json`. **Pendiente:** que la API lea ese archivo (o use un balanceador)
en lugar del host fijo.

## Ejemplo: el último tinaco, resuelto dentro de una zona

Situación: en la sucursal centro queda **1** tinaco del producto 1 y dos clientes
compran al mismo tiempo.

```sql
-- Ambas compras ocurren en pg_centro, cada una en su propia transacción:
BEGIN;
INSERT INTO pedidos(cliente_usuario_id, sucursal_id, zona, total)
VALUES (:cliente, 1, 'centro', 100) RETURNING id;
INSERT INTO detalle_pedido(pedido_id, producto_id, cantidad, precio_unitario)
VALUES (:pedido, 1, 1, 100);   -- dispara trg_descuento_inventario
COMMIT;
```

El trigger ejecuta:

```sql
UPDATE inventario_sucursal SET existencias = existencias - 1
 WHERE sucursal_id = 1 AND producto_id = 1 AND existencias >= 1;
-- Si no actualizó ninguna fila: RAISE EXCEPTION ... ERRCODE 'P0001'
```

1. El `UPDATE` de la primera transacción bloquea la fila del inventario.
2. La segunda espera ese bloqueo. Cuando la primera confirma, PostgreSQL **vuelve a evaluar** `existencias >= 1` sobre el valor nuevo (0). No actualiza nada y lanza `P0001`.
3. La segunda transacción se revierte completa: no queda pedido, detalle, entrega ni pago huérfano. La API responde `409 Stock insuficiente`.

**Evidencia:** `backend/tests/test_postgres_concurrency.py::test_dos_compradores_ultimo_tinaco`
lanza las dos compras en paralelo y comprueba que exactamente una gana y el stock queda en
0. `test_integracion_api.py::test_stock_insuficiente_revierte_pedido` comprueba lo mismo a
través de la API. El `CHECK (existencias >= 0)` es una segunda barrera.

## Criterios de aceptación del Issue

- [x] Patrones de lectura/escritura documentados
- [x] Regla de fragmentación y asignación por zona descritas
- [x] Directorio de fragmentos preliminar
- [x] Ejemplo del último tinaco resuelto transaccionalmente dentro de una zona

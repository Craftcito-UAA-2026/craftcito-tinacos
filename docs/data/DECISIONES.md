# Ingeniería de Datos I — Estado inicial y decisiones

## Fragmentación

- 3 fragmentos físicos PostgreSQL: `pg_norte` / `pg_centro` / `pg_sur`.
- Directorio explícito en `backend/app/config.py`, DSNs por zona.
- Sucursales ficticias por zona, ID 1 en cada nodo.
- Pedidos, inventario, detalles, pagos simulados y entregas quedan en su fragmento.
- Productos y categorías se siembran con el mismo catálogo en todos los nodos. **No hay sincronización continua del catálogo**.
- La autoridad de usuarios es `pg_centro` (usuarios no tienen FK transfrontera automática desde otros fragmentos; se valida identidad en API).

## Consistencia y CAP

Se busca **consistencia transaccional para inventario en cada fragmento**. La confirmación escribe un pedido, detalles, pago simulado, entrega y outbox en una sola transacción. El trigger `trg_descuento_inventario` realiza `UPDATE ... WHERE existencias >= cantidad`. Si no alcanza, genera excepción y se revierte la operación. Esta prueba aún debe ejercitarse en PostgreSQL real bajo concurrencia.

Con replicación futura se priorizará consistencia por fragmento frente a disponibilidad de escrituras en particiones de red. Todavía no se puede afirmar consenso, promoción segura ni réplicas sincronizadas.

## Requisitos SQL ya expresados como código

- PK y FK, CHECK, índices, función `fn_stock_disponible`, procedimiento `sp_ajustar_inventario`, trigger `trg_descuento_inventario`.
- Monitoreo inicial por consulta pg_stat_activity y pg_database_size.
- `eventos_outbox` para transmisión eventual a MongoDB, reintentos/idempotencia.

## Pendientes explícitos

1. Agregar secundarios por zona y coordinación de failover/split-brain.
2. Probar pérdida de nodo, partición de red y recuperación segura.
3. Cifrado PostgreSQL TLS y volumen cifrado; separar cuentas de servicio y admin.
4. Sharding real en MongoDB y justificar shard key (candidata: `pedido_id` hashed; el costo son informes por zona).
5. Fragmentación por consultas y pruebas de carga con 100 mil filas en base de datos (script actual genera CSV sintético).
6. Directorio de fragmentos persistente y migración si hay más sucursales.

**Aviso:** MongoDB tiene un solo contenedor en este MVP; no confundir analítica con sharding/replica set.

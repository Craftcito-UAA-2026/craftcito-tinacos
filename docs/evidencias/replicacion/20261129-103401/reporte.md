# Prueba de replicación y conmutación — 2026-11-29T10:34:02-06:00

## 1. Estado inicial
| Nodo | en recuperación (t = secundario) | pedidos |
|---|---|---|
| pg_primario | f | 100000 |
| pg_replica_a | t | 100000 |
| pg_replica_b | t | 100000 |
    pg_replica_a|streaming|quorum
    pg_replica_b|streaming|quorum

## 2. Replicación de una escritura
- pg_replica_a ve la fila testigo: 1
- pg_replica_b ve la fila testigo: 1

## 3. Pérdida del nodo primario (docker stop pg_primario)
- Nuevo primario elegido por el árbitro: **pg_replica_a** en 18 s
- pg_replica_b sigue al nuevo primario y ve la escritura posterior: 1

## 4. Reincorporación del primario caído como secundario (re-sincronización)
- pg_primario en recuperación: t ; filas testigo: 1

## 5. Partición de red del primario vigente (pg_replica_a)
- Con pg_replica_a aislado de la red, el árbitro eligió: **pg_primario**
- Mientras está aislado, una escritura en pg_replica_a NO se confirma (no hay réplica síncrona):
  - el COMMIT quedó en espera y se canceló a los 8 s (prioridad a la consistencia)
- pg_replica_a regresa a la red; solo lectura (fencing): on
- El nodo aislado rechaza escrituras: no hay dos primarios
- Filas escritas durante la partición que llegaron al primario vigente (pg_primario): 1
- Escritura sin confirmar del nodo aislado: en pg_replica_a=1, en pg_primario=0 (el cliente nunca recibió confirmación; el nodo aislado se re-clona y la descarta)

## 6. Estado final
| Nodo | en recuperación | pedidos |
|---|---|---|
| pg_primario | f | 100000 |
| pg_replica_a | f | 100000 |
| pg_replica_b | t | 100000 |

Eventos del árbitro: eventos_arbitro.jsonl · Monitoreo: monitoreo_ultimos.jsonl

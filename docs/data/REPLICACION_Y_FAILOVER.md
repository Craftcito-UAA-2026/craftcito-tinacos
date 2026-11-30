# Replicación primario-secundario, elección de primario y monitoreo

> **Estado:** propuesta técnica implementada y probada en laboratorio. La postura
> CAP, la regla de elección y el quórum son **decisiones del equipo** (lineamientos
> §5.2): deben revisarse, aceptarse o cambiarse y registrarse en `Craftcito_GitHub/docs/DECISIONES.md`.

## Qué cubre (Ingeniería de Datos I, puntos 3, 5 y 6)

| Requisito | Dónde |
|---|---|
| Replicación primario-secundario | `infra/replicacion/compose.yaml`, `nodo.sh` (streaming físico + slots) |
| Elección del nuevo primario | `backend/scripts/arbitro_failover.py` → `elegir_nuevo_primario` |
| Prueba de pérdida de nodo y de partición de red | `infra/replicacion/prueba_failover.sh` |
| Sincronización de nodos | reapuntado de secundarios + re-clonado del primario caído |
| Monitoreo de nodos, conexiones y almacenamiento | `monitoreo.jsonl` del árbitro y `GET /v1/admin/metrics` |
| Datos con volumen real | `03_datos_sinteticos.sql`: 100 000 pedidos + 100 000 detalles |

## Topología del laboratorio

```text
                    ┌────────────── árbitro (Python, DB-API psycopg) ─────────────┐
                    │ sondea cada 2 s · elige · reconfigura · aísla · registra   │
                    └───────┬───────────────────┬───────────────────┬────────────┘
                            │                   │                   │
                   pg_primario ──WAL──▶ pg_replica_a      pg_replica_b ◀──WAL──┘
                   (lectura/escritura)   (hot standby)     (hot standby)
                   synchronous_standby_names = 'ANY 1 (pg_replica_a, pg_replica_b)'
```

El laboratorio replica el fragmento **centro** (autoridad de usuarios). Cada fragmento
de producción (norte, centro, sur) usaría el mismo patrón: un primario y sus secundarios.

## Funcionamiento

1. **Arranque.** `nodo.sh` inicializa el primario (rol de replicación sin acceso a datos,
   regla `pg_hba`, esquema y carga sintética). Cada secundario se clona con
   `pg_basebackup -R -C -S <nombre>`: el *slot* impide que el primario recicle WAL que
   la réplica aún no recibe.
2. **Consistencia propuesta (CP).** Al detectar réplicas en *streaming*, el árbitro fija
   `synchronous_standby_names = 'ANY 1 (...)'`: un `COMMIT` solo se confirma cuando al menos
   una réplica lo escribió. Si ninguna réplica responde, el primario **espera** en lugar de
   confirmar: se sacrifica disponibilidad de escritura para no perder pedidos ni vender el
   mismo tinaco dos veces tras una conmutación.
3. **Detección.** Tres sondeos fallidos seguidos (≈6 s) marcan al primario como caído.
4. **Elección.** Entre los secundarios alcanzables gana el de **mayor LSN recibido** (el que
   tiene más historial); empate → nombre menor. Se ejecuta `pg_promote()`.
5. **Sincronización.** Los demás secundarios reciben `primary_conninfo` hacia el nuevo
   primario (`ALTER SYSTEM` + `pg_reload_conf()`); siguen la nueva línea de tiempo
   (`recovery_target_timeline = latest`). El primario caído se reincorpora como secundario
   re-clonándose desde el nuevo primario.
6. **Partición / split-brain.** Si el primario anterior reaparece aceptando escrituras, el
   árbitro lo deja en `default_transaction_read_only = on` y corta sus sesiones (fencing).
   Además, sin réplicas síncronas alcanzables, sus `COMMIT` nunca se confirman.

### Limitaciones conocidas (para defensa)

- El árbitro es **un solo proceso**: si se cae, no hay conmutación (no hay consenso tipo
  Raft/etcd). Alternativa evaluada: Patroni + etcd con tres miembros; se descartó por
  complejidad del laboratorio, pero es la opción para producción.
- El fencing depende de que el árbitro alcance al nodo aislado; el árbitro y los nodos
  deben estar en redes distintas para nodos remotos (VPN, ver `docs/security`).
- La aplicación aún usa DSN fijos por zona; con replicación debe leer
  `primario_actual.json` (directorio de nodos) o apuntar a un balanceador.

## Cómo ejecutar

```powershell
docker compose -f infra/replicacion/compose.yaml --env-file .env up -d --build --wait
bash infra/replicacion/prueba_failover.sh
docker compose -f infra/replicacion/compose.yaml --env-file .env down -v
```

`.env` debe incluir `REPL_USER` y `REPL_PASSWORD` (ver `.env.example`).

## Resultados

Ver la carpeta más reciente en `docs/evidencias/replicacion/`.

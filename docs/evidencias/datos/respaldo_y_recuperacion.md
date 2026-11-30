# Evidencia: respaldo firmado y prueba de recuperación (2026-11-29)

Comando: `bash scripts/backup.sh --probar`

| Fragmento | Respaldo (`pg_dump -Fc`) | Firma Ed25519 | Pedidos original | Pedidos restaurados |
|---|---:|---|---:|---:|
| norte | 921 082 bytes | Íntegra | 30 000 | 30 000 ✅ |
| centro | 1 362 399 bytes | Íntegra | 45 002 | 45 002 ✅ |
| sur | 775 175 bytes | Íntegra | 25 000 | 25 000 ✅ |

- La restauración se hace en un contenedor PostgreSQL desechable, sin tocar los nodos.
- Antes de restaurar se verifica la firma: un respaldo alterado se rechaza (`tests/test_firma_respaldo.py`).
- Retención: 7 respaldos por zona. Llave privada en `runtime/llaves/` y respaldos en `backups/` (ambos fuera de Git).
- Esquema propuesto para producción: respaldo lógico diario + WAL continuo hacia las réplicas (`infra/replicacion`), que permite recuperación a un punto en el tiempo.

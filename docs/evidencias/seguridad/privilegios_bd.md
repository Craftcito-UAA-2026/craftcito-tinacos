# Evidencia: cuentas separadas y seudonimización en PostgreSQL (pg_centro)

Fecha: 2026-11-29 · Script: `scripts/aplicar_seguridad_bd.sh` → `database/002_seguridad.sql`

| Cuenta | Prueba | Resultado |
|---|---|---|
| Servicio API (`craftcito_api`) | `SELECT count(*) FROM productos` | 719 (permitido) |
| Servicio API | `DELETE FROM productos ...` | `permission denied for table productos` |
| Servicio API | `CREATE TABLE x(i int)` | `permission denied for schema public` |
| Analítica (`craftcito_analitica`) | `SELECT email FROM usuarios` | `permission denied for table usuarios` |
| Analítica | `SELECT ... FROM v_usuarios_seudonimizados` | `U-b0293963…` / `c***@<dominio>` (seudónimo + enmascarado) |
| Analítica | `SELECT sal FROM config_seudonimo` | `permission denied for table config_seudonimo` |
| Analítica | `UPDATE productos SET precio=0` | `cannot execute UPDATE in a read-only transaction` |

La cuenta administrativa (`DB_USER`) solo se usa para migraciones, semillas y respaldos;
la API atiende con la cuenta de servicio (`compose.yaml`, servicio `api`).

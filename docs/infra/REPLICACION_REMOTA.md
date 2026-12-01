# Replicación física remota Azure → Windows (laboratorio)

> **Esto NO es la base de producción.** Es un laboratorio independiente, con su propio volumen, red y
> credenciales, y con datos sintéticos. No hay replicación de producción, alta disponibilidad completa
> ni *failover* automático entre Azure y Windows.

## 1. Dos laboratorios distintos

| | Laboratorio local (2026-11-29) | Laboratorio remoto (2026-12-01) |
|---|---|---|
| Dónde | Un solo equipo: `infra/replicacion/compose.yaml` | Dos máquinas: Azure (primario) y laptop Windows (secundario) |
| Nodos | 1 primario + 2 secundarios + árbitro | 1 primario + 1 secundario |
| Red | Red Docker local | WireGuard + túnel SSH |
| Tipo | Streaming con slots | Streaming **asíncrono, sin slot** |
| Failover | Sí: el árbitro promueve un secundario (pérdida de nodo y partición) | **No** |
| Evidencia | `docs/evidencias/replicacion/20261129-103401/`, `docs/data/REPLICACION_Y_FAILOVER.md` | Resultados en §3; capturas pendientes (§6) |
| Demuestra | Elección del nuevo primario, sincronización y *split-brain* evitado | Que la réplica funciona entre máquinas distintas por un canal seguro |

## 2. Topología del laboratorio remoto

```
Windows (10.8.0.50)                                         Azure vm-craftcito (10.8.0.1)
craftcito-replica-windows (hot standby, PG16)               craftcito-replica-remota / pg_primario (PG16)
  └─ host.docker.internal:56435                               └─ 127.0.0.1:56432 (solo loopback)
       └─ ssh -L 127.0.0.1:56435:127.0.0.1:56432 ─WireGuard─► sshd (excepción Match, solo ese destino)
```

- No se abrió ningún puerto en Azure: 56432/tcp sale **filtrado** en el nmap externo.
- `AllowTcpForwarding no` sigue siendo la regla global. La excepción está en
  `infra/replicacion_remota/sshd_excepcion_replica.conf`: un usuario, una IP de origen, una IP local y un
  solo destino (`PermitOpen`). Se validó con `sshd -t` y `sshd -T` antes de recargar.

## 3. Resultados (reportados por el equipo el 2026-12-01)

| Comprobación | Primario (Azure) | Secundario (Windows) |
|---|---|---|
| `pg_is_in_recovery()` | false | true |
| Pedidos sintéticos | 100 000 | 100 000 |
| Clonación | — | `pg_basebackup` |
| Estado | `pg_stat_replication`: streaming, async | Recibe y aplica WAL |
| LSN | `sent_lsn` = `replay_lsn` en la consulta realizada | |
| Escritura nueva | `prueba_replicacion` id 1: «Replicacion remota Craftcito Azure a Windows» | La misma fila apareció sola, con fecha 2026-12-01 21:26:02.941756 UTC |

La contraseña temporal se quitó de las variables de entorno de PowerShell.

## 4. Scripts reproducibles

**Azure (primario)**: `infra/replicacion_remota/primario.sh`. Reutiliza el nodo del laboratorio local con
otro nombre de proyecto. Las credenciales van en `.env.replica-remota` (600, ignorado por Git) y deben ser
distintas de las de producción.

```bash
bash infra/replicacion_remota/primario.sh iniciar
bash infra/replicacion_remota/primario.sh comprobar          # pg_stat_replication y bytes pendientes
bash infra/replicacion_remota/primario.sh escribir "mensaje"
bash infra/replicacion_remota/primario.sh detener            # conserva el volumen
```

**Windows (secundario)**: `infra/replicacion_remota/secundario_windows.ps1`.

```powershell
.\infra\replicacion_remota\secundario_windows.ps1 -Accion tunel -UsuarioReplica <usuario>   # dejar abierta
```

```powershell
.\infra\replicacion_remota\secundario_windows.ps1 -Accion comprobar -UsuarioReplica <usuario> -UsuarioBd <DB_USER del laboratorio>
```

Acciones disponibles: `clonar`, `iniciar`, `comprobar`, `detener`, `reanudar`, `proteger-credencial` y
`reclonar`.

**Probado en local 🧪** con un primario desechable en el puerto 56499 (sin tocar el contenedor real):

- `clonar` deja `primary_conninfo` **sin contraseña** (usa un passfile 600 dentro del volumen) y entra en
  streaming;
- una fila escrita en el primario aparece en el secundario;
- `detener`, escribir en el primario y `reanudar` hacen que el secundario se ponga al día;
- `proteger-credencial` migra un clon antiguo que tenía la contraseña en `primary_conninfo`.

### Credencial persistida en el secundario

`pg_basebackup -R` suele escribir la contraseña dentro de `postgresql.auto.conf` en el volumen de Docker
Desktop. Para el clon actual se recomienda ejecutar una vez:

```powershell
.\infra\replicacion_remota\secundario_windows.ps1 -Accion proteger-credencial -UsuarioReplica <usuario> -UsuarioBd <DB_USER>
```

La clave se pide con `Read-Host -AsSecureString`, viaja por stdin y no queda en el historial, en
variables ni en `docker inspect`. El passfile queda con permisos 600 y dueño `postgres`. Además, el disco
de la laptop debe estar cifrado (BitLocker).

## 5. Limitaciones y riesgos

- **Asíncrona:** una transacción confirmada en Azure puede no haber llegado aún a Windows (RPO > 0).
- **Sin slot:** decisión deliberada para que el primario **no acumule WAL sin límite** si la laptop se
  apaga días. A cambio, si la desconexión dura más que el WAL retenido (`wal_keep_size=512MB` en el nodo
  del laboratorio), el secundario registra `requested WAL segment ... has already been removed` y hay que
  **volver a clonar** (`-Accion reclonar`). La acción `reanudar` detecta ese mensaje.
- **Sin failover:** promover el secundario de Windows sería un procedimiento manual (`pg_promote()`) y
  dejaría a la aplicación sin cambiar de destino. No se ofrece como alta disponibilidad.
- La replicación viaja cifrada por WireGuard y SSH, pero PostgreSQL no usa TLS propio en este
  laboratorio (`sslmode=prefer`). La identidad del servidor se verifica con la llave de host de SSH.

## 6. Cobertura de Ingeniería de Datos IV.a.5

| Parte del requisito | Cubierto por | Estado |
|---|---|---|
| Replicación primario-secundario | Laboratorio local y laboratorio remoto | ✅ laboratorio |
| Entre máquinas distintas | Laboratorio remoto | ✅ laboratorio · 📸 capturas |
| Pérdida de nodo y elección del nuevo primario | Laboratorio local (`prueba_failover.sh`, árbitro) | ✅ laboratorio |
| Partición de red | Laboratorio local | ✅ laboratorio |
| Sincronización tras la reconexión | Local (reincorporación) y remoto (`detener` → escritura → `reanudar`, probado con contenedores desechables) | 🧪 · falta repetirlo con el nodo remoto real |
| Prueba en vivo en la defensa | Ensayar el laboratorio local (más controlable) y mostrar el remoto como evidencia | ⏳ |

**Capturas pendientes**, en `docs/evidencias/replicacion/2026-12-01_remota/`:

1. `pg_stat_replication` en Azure (streaming, async, LSN).
2. `pg_is_in_recovery()` y `pg_stat_wal_receiver` en Windows.
3. Conteo de 100 000 pedidos en ambos nodos.
4. La fila de `prueba_replicacion` en los dos lados.
5. `sshd -T` con la excepción aplicada a esa conexión.
6. `wg show` con ambos *peers*.

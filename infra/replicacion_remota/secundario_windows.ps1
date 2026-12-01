<#
Laboratorio de replicación REMOTA — nodo secundario en la laptop Windows (Docker Desktop).
NO es producción ni alta disponibilidad: réplica física asíncrona, sin slot, sin failover.

Ruta de red: contenedor -> host.docker.internal:56435 -> túnel SSH (127.0.0.1:56435)
             -> WireGuard 10.8.0.1 -> 127.0.0.1:56432 en Azure (pg_primario).

  .\infra\replicacion_remota\secundario_windows.ps1 -Accion tunel        # deja el túnel abierto (otra terminal)
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion clonar       # pg_basebackup (volumen vacío)
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion iniciar
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion comprobar
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion detener      # conserva el volumen
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion reanudar     # tras detener o desconectarse
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion proteger-credencial
  .\infra\replicacion_remota\secundario_windows.ps1 -Accion reclonar     # si el primario ya recicló el WAL

La contraseña de replicación se pide con Read-Host -AsSecureString y viaja por stdin al
contenedor: no queda en variables de entorno, en el historial ni en `docker inspect`.
Dentro del volumen se guarda en un passfile (600, dueño postgres), no en primary_conninfo.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)]
  [ValidateSet('tunel', 'clonar', 'iniciar', 'comprobar', 'detener', 'reanudar', 'proteger-credencial', 'reclonar')]
  [string]$Accion,
  [string]$Servidor = 'craftcito@10.8.0.1',
  [int]$PuertoLocal = 56435,
  [int]$PuertoRemoto = 56432,
  [string]$HostPrimario = 'host.docker.internal',
  [string]$UsuarioReplica = $env:REPL_USER,
  # Rol administrador copiado del primario (su DB_USER); el secundario no tiene otro.
  [string]$UsuarioBd = $(if ($env:DB_USER) { $env:DB_USER } else { 'postgres' }),
  [string]$Contenedor = 'craftcito-replica-windows',
  [string]$Volumen = 'craftcito_replica_windows_data',
  [string]$Imagen = 'postgres:16-alpine',
  # Opcional (pruebas automatizadas); si se omite, se pide con Read-Host.
  [securestring]$Clave
)
# 'Continue': en PowerShell 5.1 la salida de error de docker/psql no debe abortar;
# los fallos reales se detectan con $LASTEXITCODE y throw explícitos.
$ErrorActionPreference = 'Continue'
$Passfile = '/var/lib/postgresql/data/replica.pgpass'

function Get-ClaveReplica {
  $segura = if ($Clave) { $Clave } else { Read-Host -AsSecureString "Contraseña de replicación ($UsuarioReplica)" }
  $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($segura)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
  finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

function Assert-Usuario {
  if (-not $UsuarioReplica) { throw 'Indica -UsuarioReplica (cuenta REPLICATION del primario).' }
  if ($UsuarioReplica -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw 'Usuario de replicación inválido.' }
}

# PowerShell 5.1 no escapa las comillas dobles al pasar argumentos a programas
# nativos: el script de shell viaja en base64 y se decodifica dentro del contenedor.
function ConvertTo-ComandoSh([string]$Script) {
  $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($Script -replace "`r", "")))
  "echo $b64 | base64 -d > /tmp/craftcito_lab.sh; sh /tmp/craftcito_lab.sh; rc=`$?; rm -f /tmp/craftcito_lab.sh; exit `$rc"
}

function Test-Tunel {
  $ok = Test-NetConnection 127.0.0.1 -Port $PuertoLocal -InformationLevel Quiet -WarningAction SilentlyContinue
  if (-not $ok) { throw "No hay túnel en 127.0.0.1:$PuertoLocal. Abre otra terminal con -Accion tunel." }
}

# primary_conninfo SIN contraseña: la toma del passfile.
$ConnInfo = "host=$HostPrimario port=$PuertoLocal user=$UsuarioReplica application_name=replica_windows passfile=$Passfile"

# Script que corre dentro del contenedor: lee la clave por stdin y escribe el passfile.
$EscribirPassfile = @"
set -eu
IFS= read -r CLAVE
CLAVE=`$(printf %s "`$CLAVE" | tr -d '\r')
printf '%s:%s:*:%s:%s\n' '$HostPrimario' '$PuertoLocal' '$UsuarioReplica' "`$CLAVE" > $Passfile
chown postgres:postgres $Passfile && chmod 600 $Passfile
"@

switch ($Accion) {
  'tunel' {
    # Solo reenvío local hacia 127.0.0.1:56432; el sshd de Azure lo permite únicamente
    # para este usuario desde 10.8.0.50 (ver infra/replicacion_remota/sshd_excepcion_replica.conf).
    Write-Host "Túnel 127.0.0.1:$PuertoLocal -> $Servidor -> 127.0.0.1:$PuertoRemoto (Ctrl+C para cerrar)"
    ssh -N -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -L "127.0.0.1:${PuertoLocal}:127.0.0.1:${PuertoRemoto}" $Servidor
  }
  'clonar' {
    Assert-Usuario; Test-Tunel
    if (docker ps -a --filter "name=^$Contenedor$" --format '{{.Names}}') { throw "Ya existe el contenedor $Contenedor. Usa -Accion reclonar si quieres rehacerlo." }
    docker volume create $Volumen | Out-Null
    $claveTexto = Get-ClaveReplica
    # pg_basebackup -R escribe standby.signal; luego se reemplaza primary_conninfo por
    # la versión sin contraseña y se crea el passfile dentro del volumen.
    $script = @"
set -eu
IFS= read -r CLAVE
CLAVE=`$(printf %s "`$CLAVE" | tr -d '\r')
D=/var/lib/postgresql/data
[ -z "`$(ls -A `$D 2>/dev/null)" ] || { echo 'El volumen no está vacío' >&2; exit 1; }
chown postgres:postgres `$D && chmod 700 `$D
printf '%s:%s:*:%s:%s\n' '$HostPrimario' '$PuertoLocal' '$UsuarioReplica' "`$CLAVE" > /tmp/pgpass
chown postgres /tmp/pgpass && chmod 600 /tmp/pgpass
su-exec postgres env PGPASSFILE=/tmp/pgpass pg_basebackup -h '$HostPrimario' -p $PuertoLocal -U '$UsuarioReplica' -D `$D -X stream -R --checkpoint=fast --progress
cp /tmp/pgpass $Passfile && chown postgres:postgres $Passfile && chmod 600 $Passfile
sed -i '/^primary_conninfo/d' `$D/postgresql.auto.conf
echo "primary_conninfo = '$ConnInfo'" >> `$D/postgresql.auto.conf
rm -f /tmp/pgpass
echo 'Clonado. primary_conninfo sin contraseña:'; grep primary_conninfo `$D/postgresql.auto.conf
"@
    $claveTexto | docker run --rm -i -v "${Volumen}:/var/lib/postgresql/data" $Imagen sh -c (ConvertTo-ComandoSh $script)
    if ($LASTEXITCODE) { throw 'pg_basebackup falló' }
    Write-Host 'Siguiente: -Accion iniciar'
  }
  'iniciar' {
    # Sin puertos publicados: se consulta con docker exec. Sin slot de replicación
    # (decisión: si la laptop se apaga días, el primario NO acumula WAL sin límite).
    docker run -d --name $Contenedor -v "${Volumen}:/var/lib/postgresql/data" $Imagen postgres -c hot_standby=on | Out-Null
    Start-Sleep 3
    docker logs --tail 5 $Contenedor
  }
  'comprobar' {
    docker exec $Contenedor psql -U $UsuarioBd -d tinacos_db -Atc "SELECT 'en_recuperacion=' || pg_is_in_recovery()"
    docker exec $Contenedor psql -U $UsuarioBd -d tinacos_db -c "SELECT status, sender_host, sender_port, flushed_lsn, latest_end_lsn, last_msg_receipt_time FROM pg_stat_wal_receiver"
    docker exec $Contenedor psql -U $UsuarioBd -d tinacos_db -c "SELECT pg_last_wal_replay_lsn() AS replay_lsn, now() - pg_last_xact_replay_timestamp() AS retraso"
    docker exec $Contenedor psql -U $UsuarioBd -d tinacos_db -Atc "SELECT 'pedidos=' || count(*) FROM pedidos"
    docker exec $Contenedor psql -U $UsuarioBd -d tinacos_db -c "SELECT * FROM prueba_replicacion ORDER BY id DESC LIMIT 3" 2>$null
    $linea = docker exec $Contenedor sh -c "grep '^primary_conninfo' /var/lib/postgresql/data/postgresql.auto.conf"
    if ($linea -match 'password=') { Write-Warning 'primary_conninfo contiene la contraseña: ejecuta -Accion proteger-credencial' }
    else { Write-Host 'primary_conninfo sin contraseña (passfile)' }
  }
  'detener' { docker stop $Contenedor | Out-Null; Write-Host "Detenido $Contenedor (el volumen $Volumen se conserva)" }
  'reanudar' {
    Test-Tunel
    docker start $Contenedor | Out-Null
    Start-Sleep 3
    $log = docker logs --since 1m $Contenedor 2>&1 | Out-String
    if ($log -match 'requested WAL segment .* has already been removed') {
      Write-Warning 'El primario ya recicló el WAL que falta: hay que volver a clonar (-Accion reclonar).'
    } else { docker logs --tail 5 $Contenedor }
  }
  'proteger-credencial' {
    # Para un secundario clonado antes con la contraseña dentro de primary_conninfo.
    Assert-Usuario
    $claveTexto = Get-ClaveReplica
    $script = $EscribirPassfile + "`n" + @"
sed -i '/^primary_conninfo/d' /var/lib/postgresql/data/postgresql.auto.conf
echo "primary_conninfo = '$ConnInfo'" >> /var/lib/postgresql/data/postgresql.auto.conf
su-exec postgres psql -U '$UsuarioBd' -d postgres -Atc 'SELECT pg_reload_conf()'
"@
    $claveTexto | docker exec -i $Contenedor sh -c (ConvertTo-ComandoSh $script)
    if ($LASTEXITCODE) { throw 'No se pudo proteger la credencial' }
    Write-Host 'Listo. Comprueba con -Accion comprobar (status=streaming).'
  }
  'reclonar' {
    $resp = Read-Host "Esto BORRA el contenedor $Contenedor y el volumen $Volumen (solo laboratorio). Escribe RECLONAR"
    if ($resp -ne 'RECLONAR') { Write-Host 'Cancelado'; return }
    if (docker ps -a --filter "name=^$Contenedor$" --format '{{.Names}}') { docker rm -f $Contenedor | Out-Null }
    docker volume rm $Volumen | Out-Null
    & $PSCommandPath -Accion clonar -Servidor $Servidor -PuertoLocal $PuertoLocal -HostPrimario $HostPrimario -UsuarioReplica $UsuarioReplica -UsuarioBd $UsuarioBd -Contenedor $Contenedor -Volumen $Volumen -Imagen $Imagen
  }
}

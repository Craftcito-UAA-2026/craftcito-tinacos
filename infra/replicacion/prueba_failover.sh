#!/usr/bin/env bash
# Prueba reproducible de pérdida de nodo y partición de red del laboratorio.
# Requiere el laboratorio arriba (ver compose.yaml). Ejecutar desde la raíz:
#   bash infra/replicacion/prueba_failover.sh
# Deja la evidencia en docs/evidencias/replicacion/<fecha>/
set -euo pipefail
export MSYS_NO_PATHCONV=1  # Git Bash en Windows: no reescribir rutas /app/...

RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
COMPOSE=(docker compose -f "$RAIZ/infra/replicacion/compose.yaml" --env-file "$RAIZ/.env")
PROYECTO=craftcito-replicacion
RED="${PROYECTO}_lab"
SALIDA="$RAIZ/docs/evidencias/replicacion/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$SALIDA"
REPORTE="$SALIDA/reporte.md"

log() { echo "$*" | tee -a "$REPORTE"; }
sql() { # sql <servicio> <consulta>
  docker exec "${PROYECTO}-$1-1" sh -c "psql -U \"\$POSTGRES_USER\" -d tinacos_db -Atc \"$2\""
}
primario_actual() {
  docker exec "${PROYECTO}-arbitro-1" python -c \
    "import json;print(json.load(open('/app/runtime/arbitro/primario_actual.json'))['primario'])" \
    2>/dev/null || echo pg_primario
}
esperar_cambio() { # esperar_cambio <primario_anterior>
  for _ in $(seq 1 30); do
    actual="$(primario_actual)"
    [ "$actual" != "$1" ] && { echo "$actual"; return 0; }
    sleep 2
  done
  echo "SIN_CAMBIO"; return 1
}
estado_nodos() {
  for nodo in pg_primario pg_replica_a pg_replica_b; do
    rec="$(sql "$nodo" "SELECT pg_is_in_recovery()" 2>/dev/null || echo 'sin respuesta')"
    pedidos="$(sql "$nodo" "SELECT count(*) FROM pedidos" 2>/dev/null || echo '-')"
    log "| $nodo | $rec | $pedidos |"
  done
}
marca() { # inserta una fila testigo en el primario indicado
  sql "$1" "INSERT INTO eventos_outbox(tipo,payload) VALUES ('prueba_failover', jsonb_build_object('paso','$2')) RETURNING id"
}
contar_marca() {
  sql "$1" "SELECT count(*) FROM eventos_outbox WHERE payload->>'paso'='$2'" 2>/dev/null || echo 0
}

log "# Prueba de replicación y conmutación — $(date -Iseconds)"
log ""
log "## 1. Estado inicial"
log "| Nodo | en recuperación (t = secundario) | pedidos |"
log "|---|---|---|"
estado_nodos
sql pg_primario "SELECT application_name, state, sync_state FROM pg_stat_replication" \
  | tee "$SALIDA/pg_stat_replication_inicial.txt" | sed 's/^/    /' >> "$REPORTE"

log ""
log "## 2. Replicación de una escritura"
marca pg_primario inicial >/dev/null
sleep 2
for nodo in pg_replica_a pg_replica_b; do
  log "- $nodo ve la fila testigo: $(contar_marca "$nodo" inicial)"
done

log ""
log "## 3. Pérdida del nodo primario (docker stop pg_primario)"
inicio=$(date +%s)
"${COMPOSE[@]}" stop pg_primario >/dev/null 2>&1
nuevo="$(esperar_cambio pg_primario)"
log "- Nuevo primario elegido por el árbitro: **$nuevo** en $(( $(date +%s) - inicio )) s"
marca "$nuevo" tras_caida >/dev/null
sleep 3
for nodo in pg_replica_a pg_replica_b; do
  [ "$nodo" = "$nuevo" ] && continue
  log "- $nodo sigue al nuevo primario y ve la escritura posterior: $(contar_marca "$nodo" tras_caida)"
done

log ""
log "## 4. Reincorporación del primario caído como secundario (re-sincronización)"
"${COMPOSE[@]}" rm -sf pg_primario >/dev/null 2>&1
docker volume rm "${PROYECTO}_datos_primario" >/dev/null
PRIMARIO_ROL=secundario PRIMARIO_FUENTE="$nuevo" "${COMPOSE[@]}" up -d --no-deps --wait pg_primario >/dev/null 2>&1
sleep 3
log "- pg_primario en recuperación: $(sql pg_primario 'SELECT pg_is_in_recovery()') ; filas testigo: $(contar_marca pg_primario tras_caida)"

log ""
log "## 5. Partición de red del primario vigente ($nuevo)"
anterior="$nuevo"
docker network disconnect "$RED" "${PROYECTO}-${anterior}-1"
elegido="$(esperar_cambio "$anterior")"
log "- Con $anterior aislado de la red, el árbitro eligió: **$elegido**"
marca "$elegido" particion >/dev/null
log "- Mientras está aislado, una escritura en $anterior NO se confirma (no hay réplica síncrona):"
if timeout 8 docker exec "${PROYECTO}-${anterior}-1" sh -c \
    "psql -U \"\$POSTGRES_USER\" -d tinacos_db -Atc \"INSERT INTO eventos_outbox(tipo,payload) VALUES ('durante_particion','{}')\"" >/dev/null 2>&1; then
  log "  - ERROR: se confirmó sin réplica"
else
  log "  - el COMMIT quedó en espera y se canceló a los 8 s (prioridad a la consistencia)"
fi
# El alias DNS del servicio se pierde al desconectar; se restaura al reconectar.
docker network connect --alias "$anterior" "$RED" "${PROYECTO}-${anterior}-1"
for _ in $(seq 1 15); do
  [ "$(sql "$anterior" 'SHOW default_transaction_read_only' 2>/dev/null)" = "on" ] && break
  sleep 2
done
log "- $anterior regresa a la red; solo lectura (fencing): $(sql "$anterior" 'SHOW default_transaction_read_only')"
if timeout 8 docker exec "${PROYECTO}-${anterior}-1" sh -c \
    "psql -U \"\$POSTGRES_USER\" -d tinacos_db -Atc \"INSERT INTO eventos_outbox(tipo,payload) VALUES ('split_brain','{}')\"" >/dev/null 2>&1; then
  log "- ERROR: el nodo aislado aceptó una escritura"
else
  log "- El nodo aislado rechaza escrituras: no hay dos primarios"
fi
log "- Filas escritas durante la partición que llegaron al primario vigente ($elegido): $(contar_marca "$elegido" particion)"
log "- Escritura sin confirmar del nodo aislado: en $anterior=$(sql "$anterior" "SELECT count(*) FROM eventos_outbox WHERE tipo='durante_particion'"), en $elegido=$(sql "$elegido" "SELECT count(*) FROM eventos_outbox WHERE tipo='durante_particion'") (el cliente nunca recibió confirmación; el nodo aislado se re-clona y la descarta)"

log ""
log "## 6. Estado final"
log "| Nodo | en recuperación | pedidos |"
log "|---|---|---|"
estado_nodos
docker exec "${PROYECTO}-arbitro-1" cat /app/runtime/arbitro/eventos.jsonl > "$SALIDA/eventos_arbitro.jsonl"
docker exec "${PROYECTO}-arbitro-1" tail -n 20 /app/runtime/arbitro/monitoreo.jsonl > "$SALIDA/monitoreo_ultimos.jsonl"
log ""
log "Eventos del árbitro: eventos_arbitro.jsonl · Monitoreo: monitoreo_ultimos.jsonl"
echo "Evidencia en $SALIDA"

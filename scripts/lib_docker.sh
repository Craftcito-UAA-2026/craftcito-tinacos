# shellcheck shell=bash
# Utilidades comunes de los scripts de operación (se cargan con `source`).
#
# Docker y sudo: en Azure el usuario `craftcito` NO pertenece al grupo docker (pertenecer
# equivale a ser root). Por eso solo los comandos de Docker se ejecutan con `sudo`;
# Git, la escritura de respaldos y todo lo demás corren con el usuario normal, de modo
# que los archivos quedan a nombre de `craftcito` y con permisos 600/700.
#
# Selección del comando (en este orden):
#   1. CRAFTCITO_DOCKER="..."  -> valor explícito (p. ej. "sudo docker" o un simulador en pruebas)
#   2. root                    -> docker
#   3. socket accesible        -> docker            (laptop con Docker Desktop)
#   4. si no                   -> sudo docker       (pide la contraseña una sola vez con sudo -v)

elegir_docker() {
  if [ -n "${CRAFTCITO_DOCKER:-}" ]; then
    read -r -a DOCKER <<< "$CRAFTCITO_DOCKER"
  elif [ "$(id -u)" = 0 ]; then
    DOCKER=(docker)
  elif docker info >/dev/null 2>&1; then
    DOCKER=(docker)
  else
    command -v sudo >/dev/null || { echo "No hay acceso a Docker ni sudo" >&2; return 1; }
    sudo -v || { echo "sudo es necesario para usar Docker" >&2; return 1; }
    DOCKER=(sudo docker)
  fi
  export DOCKER_ELEGIDO="${DOCKER[*]}"
}

# Conteo de documentos e índices por colección (excluye admin, config y local y las vistas).
# Salida, una línea por colección:  <base>.<colección> docs=<n> idx=<n>
# shellcheck disable=SC2034  # la usan los scripts que cargan este archivo
MONGO_CONTEO_JS='db.adminCommand({listDatabases:1}).databases.map(d=>d.name).filter(n=>!["admin","config","local"].includes(n)).sort().forEach(n=>{const x=db.getSiblingDB(n);x.getCollectionInfos({type:"collection"}).map(i=>i.name).sort().forEach(c=>print(n+"."+c+" docs="+x.getCollection(c).countDocuments({})+" idx="+x.getCollection(c).getIndexes().length))})'

# Consulta de conteos de PostgreSQL (misma en respaldo y restauración).
# shellcheck disable=SC2034
PG_CONTEO_SQL="SELECT 'productos='||(SELECT count(*) FROM productos)||' inventario='||(SELECT count(*) FROM inventario_sucursal)||' pedidos='||(SELECT count(*) FROM pedidos)||' usuarios='||(SELECT count(*) FROM usuarios)"

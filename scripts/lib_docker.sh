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

# Valor de una variable en un archivo .env sin ejecutarlo (la última definición gana, como
# en Compose; quita comillas y retornos de carro).
valor_env() {  # valor_env <archivo> <VARIABLE>
  local v
  v=$(sed -n "s/^$2=//p" "$1" | tail -n1 | tr -d '\r')
  case "$v" in
    \"*\") v=${v#\"}; v=${v%\"} ;;
    \'*\') v=${v#\'}; v=${v%\'} ;;
  esac
  printf '%s' "$v"
}

# Cuentas de PostgreSQL y MongoDB: presentes, sin valores de ejemplo y DISTINTAS entre sí
# dentro de cada motor (administrativa, API, analítica y worker), también las contraseñas:
# con una contraseña compartida bastaría conocer el nombre de la otra cuenta para usarla.
# Muestra nombres de variables, nunca valores.
validar_cuentas_env() {  # validar_cuentas_env <archivo .env>
  local archivo="$1" grupo a b i j fallos=0 nombres
  for grupo in "DB DB_APP DB_ANA DB_WORKER" "MONGO MONGO_WORKER"; do
    read -r -a nombres <<< "$grupo"
    for a in "${nombres[@]}"; do
      [[ "$(valor_env "$archivo" "${a}_USER")" =~ [^[:space:]] ]] || { echo "${a}_USER falta o está vacía" >&2; fallos=1; }
      [[ "$(valor_env "$archivo" "${a}_PASSWORD")" =~ [^[:space:]] ]] || { echo "${a}_PASSWORD falta o está vacía" >&2; fallos=1; }
    done
    for ((i = 0; i < ${#nombres[@]}; i++)); do
      a=${nombres[i]}
      case "$(valor_env "$archivo" "${a}_PASSWORD")" in
        CAMBIAR_*) echo "${a}_PASSWORD conserva el valor de ejemplo" >&2; fallos=1 ;;
      esac
      for ((j = i + 1; j < ${#nombres[@]}; j++)); do
        b=${nombres[j]}
        if [ "$(valor_env "$archivo" "${a}_USER")" = "$(valor_env "$archivo" "${b}_USER")" ]; then
          echo "${a}_USER y ${b}_USER deben ser cuentas distintas" >&2; fallos=1
        fi
        if [ "$(valor_env "$archivo" "${a}_PASSWORD")" = "$(valor_env "$archivo" "${b}_PASSWORD")" ]; then
          echo "${a}_PASSWORD y ${b}_PASSWORD deben ser contraseñas distintas" >&2; fallos=1
        fi
      done
    done
  done
  return "$fallos"
}

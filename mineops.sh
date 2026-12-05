#!/bin/bash
# mineops.sh — asistente de MineOpsDocker.
#   ./mineops.sh init                 crea .env (contraseñas aleatorias), carpetas y redes Docker
#   ./mineops.sh up | down | status   arranca / para / estado de todo el stack
#   ./mineops.sh admin                crea el usuario administrador del panel
#   ./mineops.sh wings-config FICHERO instala la config del nodo (la que da el panel) con las rutas correctas
#   ./mineops.sh eggs                 ajusta los eggs de Minecraft para Velocity (tras instalar/actualizar el panel)
#   ./mineops.sh reload               recarga la config de Velocity sin reiniciar
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
c_ok(){ printf '\033[32m✔\033[0m %s\n' "$*"; }; c_info(){ printf '\033[36m➜\033[0m %s\n' "$*"; }; die(){ printf '\033[31m✘ %s\033[0m\n' "$*" >&2; exit 1; }
get(){ grep -E "^$1=" .env 2>/dev/null | head -1 | cut -d= -f2- | sed 's/ #.*//;s/[[:space:]]*$//;s/^"//;s/"$//'; }
need(){ command -v "$1" >/dev/null || die "Falta '$1'. Instálalo primero ($2)."; }

cmd_init(){
  need docker "https://docs.docker.com/engine/install/"; docker compose version >/dev/null || die "Falta el plugin docker compose v2"
  if [ ! -f .env ]; then
    cp .env.example .env
    for k in DB_PASSWORD MYSQL_ROOT_PASSWORD; do sed -i "s|^$k=.*|$k=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 32)|" .env; done
    c_ok ".env creado con contraseñas aleatorias. ⚠ Edita los dominios (MC_DOMAIN, PANEL_DOMAIN, WINGS_DOMAIN, MAP_DOMAIN)."
  else c_info ".env ya existe: no lo toco"; fi
  D=$(get MC_DATA); D=${D:-/opt/mineops}; case "$D" in /*) ;; *) die "MC_DATA debe ser una ruta absoluta";; esac
  sudo mkdir -p "$D"/{velocity,servers,pterodactyl/panel/app,pterodactyl/panel/mariadb,pterodactyl/wings} "$(get DYNMAP_CACHE_DIR)" "$(get DYNMAP_WEB_DIR)"
  [ -e "$D/pterodactyl/wings/config.yml" ] || sudo touch "$D/pterodactyl/wings/config.yml"
  c_ok "carpetas de datos en $D"
  W=$(get TRAEFIK_NETWORK); W=${W:-web}; N=$(get MC_NETWORK); N=${N:-mineops}; SN=$(get MC_SUBNET); SN=${SN:-172.24.0.0/16}
  docker network inspect "$W" >/dev/null 2>&1 || { docker network create "$W" >/dev/null; c_ok "red $W creada (la de Traefik)"; }
  docker network inspect "$N" >/dev/null 2>&1 || { docker network create --subnet "$SN" "$N" >/dev/null; c_ok "red $N creada ($SN, gateway ${SN%0/*}1)"; }
  for d in velocity pterodactyl/panel pterodactyl/wings dynmap-web; do r=$(realpath --relative-to="$d" .env); ln -sfn "$r" "$d/.env"; done
  c_ok "enlaces .env en cada carpeta (así también funciona 'cd velocity && docker compose up -d')"
  docker ps --format '{{.Names}}' | grep -qi traefik || c_info "No veo Traefik en marcha: necesitas un proxy inverso con la red '$W' y el certresolver '$(get TRAEFIK_CERTRESOLVER)'. Ver README."
  echo; c_info "Siguiente: ./mineops.sh up  →  ./mineops.sh admin  →  crear el nodo en el panel  →  ./mineops.sh wings-config config.yml"
}
cmd_up(){ [ -f .env ] || die "Primero: ./mineops.sh init"; docker compose up -d; c_ok "stack arrancado"; cmd_status; }
cmd_down(){ docker compose down; }
cmd_status(){ docker ps --format '  {{.Names}}\t{{.Status}}' --filter name=velocity --filter name=pterodactyl --filter name=dynmap-web; }
cmd_admin(){ docker exec -it pterodactyl-panel php artisan p:user:make; }
cmd_wings_config(){
  f=${1:-}; [ -s "$f" ] || die "Uso: ./mineops.sh wings-config config.yml   (copia el bloque 'Configuration' del nodo en el panel)"
  D=$(get MC_DATA); D=${D:-/opt/mineops}; t="$D/pterodactyl/wings/config.yml"
  sudo cp "$f" "$t"
  sudo sed -i -E "s#^(  root_directory:).*#\1 $D/servers#; s#^(  data:).*#\1 $D/servers/volumes#; s#^(  archive_directory:).*#\1 $D/servers/archives#; s#^(  backup_directory:).*#\1 $D/servers/backups#" "$t"
  grep -q "^  root_directory:" "$t" || sudo sed -i "s#^system:#system:\n  root_directory: $D/servers\n  data: $D/servers/volumes\n  archive_directory: $D/servers/archives\n  backup_directory: $D/servers/backups#" "$t"
  sudo chmod 600 "$t"; docker restart pterodactyl-wings >/dev/null 2>&1 || true
  c_ok "config de wings instalada en $t (rutas -> $D/servers) y wings reiniciado"
}
cmd_eggs(){ sudo bash extras/ptero-eggs/ptero-eggs.sh; }
cmd_reload(){ D=$(get MC_DATA); echo "velocity reload" | sudo tee "${D:-/opt/mineops}/velocity/.console" >/dev/null; sleep 2; docker logs --tail 2 velocity; }
case "${1:-}" in
  init) cmd_init;; up) cmd_up;; down) cmd_down;; status) cmd_status;; admin) cmd_admin;;
  wings-config) shift; cmd_wings_config "${1:-}";; eggs) cmd_eggs;; reload) cmd_reload;;
  *) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//';;
esac

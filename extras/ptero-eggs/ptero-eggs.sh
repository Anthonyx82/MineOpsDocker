#!/bin/bash
# ptero-eggs.sh — ajusta los eggs de Minecraft del panel para que funcionen detrás de Velocity (como Aternos):
# EULA aceptada, online-mode=false en el servidor, reenvío "modern" de Velocity con su secreto (Paper/Purpur/Fabric),
# whitelist desactivada al crear y Java 25 primero. Idempotente. EJECÚTALO tras instalar y tras CADA actualización del panel.
set -euo pipefail
cd "$(dirname "$0")"
get(){ grep -E "^$1=" ../../.env 2>/dev/null | head -1 | cut -d= -f2- | sed 's/ #.*//;s/^"//;s/"$//' ; }
MC_DATA=${MC_DATA:-$(get MC_DATA)}; ONLINE=${PROXY_ONLINE_MODE:-$(get PROXY_ONLINE_MODE)}
S=${MC_DATA:-/opt/mineops}/velocity/forwarding.secret
[ -s "$S" ] || { echo "No existe $S: arranca Velocity una vez primero"; exit 1; }
install -m600 "$S" /tmp/vsecret; printf '%s' "${ONLINE:-true}" > /tmp/vonline
docker cp /tmp/vsecret pterodactyl-panel:/tmp/vsecret; docker cp /tmp/vonline pterodactyl-panel:/tmp/vonline; rm -f /tmp/vsecret /tmp/vonline
docker cp ptero-eggs.php pterodactyl-panel:/tmp/ptero-eggs.php
docker exec pterodactyl-panel sh -c "php /tmp/ptero-eggs.php; rm -f /tmp/ptero-eggs.php /tmp/vsecret /tmp/vonline"

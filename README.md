# MineOpsDocker

**Tu propio «Aternos» en casa con Docker:** una red de Minecraft autoalojada en la que creas servidores desde una web
(**Pterodactyl**) y cada uno tiene **su propio subdominio** (`survival.tudominio.com`, `mods.tudominio.com`…) sin abrir
ni un puerto más: todos los jugadores entran por el **25565** de **Velocity** y Velocity los reparte. Incluye un **mapa
Dynmap por HTTPS** que sigue disponible aunque el servidor esté apagado.

Es el hermano de [BlackOpsDocker](https://github.com/Anthonyx82/BlackOpsDocker) (Traefik + monitorización), que pone el
proxy inverso y los certificados. Tutorial completo en español:
**https://www.web82.es/html/SysAdmin/mineopsdocker.html**

![Arquitectura](docs/arquitectura.svg)

## Qué incluye

| Carpeta | Qué es | Contenedores |
|---|---|---|
| `velocity/` | Proxy de Minecraft (Velocity 4). Única entrada pública, reparte por dominio (*forced hosts*). | `velocity` |
| `pterodactyl/panel/` | Panel web de Pterodactyl para crear y gestionar servidores. | `pterodactyl-panel`, `-db`, `-redis` |
| `pterodactyl/wings/` | Demonio que crea los contenedores de cada servidor. | `pterodactyl-wings` |
| `dynmap-web/` | Mapa Dynmap siempre online (nginx: en vivo o mapa guardado). | `dynmap-web` |
| `extras/` | Automatización: subdominios solos, eggs listos para Velocity, caché del mapa. | scripts + systemd |

**Ventajas frente a abrir un puerto por servidor:** un solo puerto en el router, los servidores no son accesibles
directamente desde Internet (solo a través de Velocity), un dominio bonito por servidor, crear/borrar servidores desde el
móvil, HTTPS en todo y configuración reproducible en Git.

## Requisitos

- Linux con **Docker** y el plugin **docker compose v2** (≥ 2.20).
- Un **dominio** con registros DNS a tu IP pública: `tudominio.com`, `panel.`, `wings.`, `mapa.` y (para los servidores)
  un comodín `*.tudominio.com` o el script `extras/ptero-autodns` con Cloudflare.
- Puertos abiertos en el router: **25565** (Minecraft) y **80/443** (Traefik).
- **Traefik** escuchando en la red Docker `web` con un *certresolver* de Let's Encrypt. Lo más fácil:
  [BlackOpsDocker](https://github.com/Anthonyx82/BlackOpsDocker) (`myresolver`). Si usas otro, cambia `TRAEFIK_NETWORK`
  y `TRAEFIK_CERTRESOLVER` en `.env`.
- ~4 GB de RAM libres para el panel y un servidor pequeño (cada servidor de Minecraft usa la RAM que le asignes).

## Puesta en marcha (15 minutos)

```bash
git clone https://github.com/Anthonyx82/MineOpsDocker.git /opt/MineOpsDocker
cd /opt/MineOpsDocker
./mineops.sh init          # crea .env con contraseñas aleatorias, carpetas de datos y redes Docker
nano .env                  # ⚠ pon tus dominios (MC_DOMAIN, PANEL_DOMAIN, WINGS_DOMAIN, MAP_DOMAIN)
./mineops.sh up            # arranca Velocity, panel, wings y mapa
./mineops.sh admin         # crea tu usuario administrador del panel
```

Velocity se prepara solo en el primer arranque: descarga su `.jar`, copia `velocity/velocity.toml.example` como
`velocity.toml` y genera el secreto de reenvío (`forwarding.secret`). Wings todavía no arranca: falta su configuración.

### Conectar el panel con wings (una sola vez)

1. Entra en `https://PANEL_DOMAIN` → **Admin → Locations → Create** (p. ej. `casa`).
2. **Admin → Nodes → Create**:
   - *FQDN*: tu `WINGS_DOMAIN` · *Communicate over SSL*: **Use SSL** · *Behind Proxy*: **Behind Proxy**
   - *Daemon Port*: **443** · *SFTP Port*: **2022** · RAM y disco: lo que quieras ceder.
3. En el nodo → **Configuration**: copia el bloque YAML a un fichero `config.yml` y ejecuta:
   ```bash
   ./mineops.sh wings-config config.yml   # lo instala con las rutas correctas y reinicia wings
   ```
4. En el nodo → **Allocation**: IP **`172.24.0.1`** (gateway de la red interna) y puertos **`25580-25609`**.
   Así los servidores solo escuchan dentro de Docker; nadie entra sin pasar por Velocity.
5. Ajusta los *eggs* de Minecraft para Velocity (EULA, reenvío moderno, sin whitelist, Java 25):
   ```bash
   ./mineops.sh eggs      # repítelo después de cada actualización del panel
   ```

### Crear un servidor

En el panel: **Admin → Servers → Create New**, egg **Paper** (o Purpur/Fabric), un puerto libre del rango, RAM y disco.
Arráncalo desde su consola. Para que los jugadores entren con `nombre.tudominio.com`:

- **Automático** (recomendado): configura `extras/ptero-autodns` (abajo). Crea la ruta en Velocity y, si das
  `CF_API_TOKEN`, el registro DNS en Cloudflare. Al borrar el servidor lo retira solo.
- **A mano**: añade en `${MC_DATA}/velocity/velocity.toml`
  ```toml
  [servers]
  	survival = "172.24.0.1:25580"
  [forced-hosts]
  	"survival.tudominio.com" = ["survival"]
  ```
  y `./mineops.sh reload`.

Detrás de Velocity funcionan sin tocar nada **Paper, Purpur y Fabric** (el egg Fabric necesita FabricProxy-Lite; el
egg de [pelican-eggs](https://github.com/pelican-eggs/minecraft) + `./mineops.sh eggs` lo dejan listo). Vanilla no
soporta el reenvío moderno.

### Mapa Dynmap

Instala el plugin **Dynmap** en un servidor, arráncalo una vez y pon en `.env`:
```bash
DYNMAP_WEB_DIR=/opt/mineops/servers/volumes/<uuid-del-servidor>/plugins/dynmap/web
```
En `plugins/dynmap/configuration.txt` del servidor deja `webserver-port: 8123` y en el panel dale una asignación
`172.24.0.1:8123` adicional. Después `docker compose up -d dynmap-web`. Para que el mapa siga visible con el servidor
apagado, activa la caché:
```bash
sudo cp extras/systemd/mineops-dynmap-cache.* /etc/systemd/system/   # ajusta la ruta del repo dentro del .service
sudo systemctl daemon-reload && sudo systemctl enable --now mineops-dynmap-cache.timer
```

## Extras

| Script | Para qué |
|---|---|
| `extras/ptero-autodns` | Cada minuto: lee los servidores del panel y publica `<nombre>.MC_DOMAIN` en Velocity (+ DNS en Cloudflare si `CF_API_TOKEN`). Necesita `PTERO_API_KEY` (panel → *Application API*, lectura). Timer: `extras/systemd/mineops-autodns.*` |
| `extras/velocity-ptero-sync` | Lo usa el anterior: escribe solo su bloque en `velocity.toml` y recarga Velocity sin reiniciar. |
| `extras/ptero-eggs/` | Ajustes de los eggs (`./mineops.sh eggs`). |
| `extras/dynmap-cache` | Guarda el estado del mapa para mostrarlo con el servidor apagado. |

Todos leen la configuración del `.env` del repositorio (o del fichero que indiques en `MINEOPS_ENV`).

## Clientes no premium (TLauncher)

En `${MC_DATA}/velocity/velocity.toml` pon `online-mode = false`, en `.env` `PROXY_ONLINE_MODE=false`, y ejecuta
`./mineops.sh reload` y `./mineops.sh eggs`. ⚠ Sin comprobación de cuentas cualquiera puede usar cualquier nombre: pon
un plugin de login (p. ej. en Velocity) si tus servidores son públicos.

## Desplegar con Portainer (stacks desde Git)

Cada carpeta es un stack independiente. Crea uno por carpeta, en este orden:

| Stack | Compose path |
|---|---|
| `velocity` | `velocity/docker-compose.yml` |
| `pterodactyl-panel` | `pterodactyl/panel/docker-compose.yml` |
| `pterodactyl-wings` | `pterodactyl/wings/docker-compose.yml` |
| `dynmap-web` | `dynmap-web/docker-compose.yml` |

1. En el host: `git clone` de este repo en una ruta fija (p. ej. `/opt/MineOpsDocker`) y `./mineops.sh init`
   (carpetas de datos, redes y `.env`).
2. Portainer → **Stacks → Add stack** → *Build method* **Repository**.
3. **Source** → *Create new source* (la primera vez) con `https://github.com/Anthonyx82/MineOpsDocker` (o tu fork).
4. **Repository reference** `refs/heads/main` y **Compose path** de la tabla.
5. **Environment variables** → *Load variables from .env file* (sube tu `.env`) y añade
   `MINEOPS_DIR=/opt/MineOpsDocker` (Portainer CE no admite rutas relativas en stacks de Git).
6. **Deploy the stack**. Para actualizar: *Pull and redeploy*. Los datos viven en `MC_DATA`, fuera del repo.

Guía con capturas: https://www.web82.es/html/SysAdmin/mineopsdocker.html#portainer

## Datos y copias de seguridad

Todo lo que importa está en **`MC_DATA`** (por defecto `/opt/mineops`): `velocity/`, `servers/` (mundos),
`pterodactyl/panel/app/` (**`.env` del panel con su `APP_KEY`: sin él no se pueden descifrar datos**),
`pterodactyl/panel/mariadb/` y `pterodactyl/wings/config.yml`. Haz copia de esa carpeta (con los servidores parados o
con `save-off` para los mundos) y de tu `.env`.

## Problemas típicos

| Síntoma | Causa / solución |
|---|---|
| Wings se reinicia en bucle | Falta `config.yml` del nodo → `./mineops.sh wings-config`. |
| El servidor no arranca: *bind source path does not exist: /run/wings/…* | Falta montar `/run/wings` (ya viene en el compose). |
| «Unable to connect to … forwarding request» | El servidor no tiene el reenvío de Velocity: `./mineops.sh eggs` y reiniciarlo. |
| «Outdated client/server» | La versión del cliente y la del servidor no coinciden (Velocity admite 1.7.2–26.x). |
| Sale el icono/MOTD de Velocity | `[ping-passthrough]` con `description`/`favicon = true` (ya en el ejemplo). |
| 502 en el mapa | El servidor con Dynmap está apagado y aún no hay caché, o `DYNMAP_WEB_DIR` mal puesto. |

## Licencia

MIT. Hecho por [Antonio Martín Sosa](https://www.web82.es) para su homelab; úsalo, cámbialo y compártelo.

#!/usr/bin/env bash
# Quita lo que puso instalar.sh. Se puede correr varias veces.
#
#   ./desinstalar.sh                 quita programas, servicios, complementos, iconos y la entrada de Dolphin
#   SECO=si ./desinstalar.sh         solo dice lo que haría
#   BORRAR_CACHE=si ./desinstalar.sh además borra la caché local de archivos (ver abajo)
#   BORRAR_ESTADO=si ./desinstalar.sh además borra el registro, la lista «Mantener descargado» y la
#                                     fecha de la sesión
#   FORZAR=si ./desinstalar.sh        sigue aunque haya archivos a medio subir (por defecto se niega)
#
# No toca nunca: tus archivos en iCloud, la conexión `icloud:` de rclone (se quita con
# `rclone config delete icloud`) ni el archivo .Trash-<uid> que hay dentro de iCloud Drive.
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
SECO="${SECO:-no}"
BORRAR_CACHE="${BORRAR_CACHE:-no}"
BORRAR_ESTADO="${BORRAR_ESTADO:-no}"

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
DATOS="$DATA/icloud-drive"
UNIDADES="$CONFIG/systemd/user"
PLUGINS="${PLUGINS:-$HOME/.local/lib/qt6/plugins}"
ICONOS="$DATA/icons/hicolor/scalable"
ENTORNO="$CONFIG/environment.d/icloud-drive.conf"
MONTAJE="$HOME/iCloud Drive"

UNIDADES_LISTA=(icloud-drive.service icloud-drive-estado.service icloud-drive-refresco.service
                icloud-drive-refresco.timer icloud-drive-sesion.service icloud-drive-sesion.timer)

paso() { printf '\n== %s\n' "$*"; }
nota() { printf '   %s\n' "$*"; }
hacer() { if [[ "$SECO" == si ]]; then printf '   [seco] %s\n' "$*"; else "$@"; fi; }
quitar() {  # borra archivos o enlaces que existan
  local f
  for f in "$@"; do
    if [[ -e "$f" || -L "$f" ]]; then hacer rm -f -- "$f"; [[ "$SECO" == si ]] || nota "quitado $f"; fi
  done
}

[[ "$SECO" == si ]] && echo "Modo en seco: no se cambia nada."

paso "Servicios"
# no parar el montaje con archivos a medio subir
SOCK="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/icloud-drive.sock"
if [[ -S "$SOCK" && "${FORZAR:-no}" != si ]]; then
  pendientes="$(curl -sf --unix-socket "$SOCK" -X POST http://x/vfs/queue 2>/dev/null \
    | python3 -I -c 'import json,sys; print(len(json.load(sys.stdin).get("queue", [])))' 2>/dev/null || echo 0)"
  if (( pendientes > 0 )); then
    echo "Hay $pendientes archivo(s) subiéndose a iCloud. Espera a que terminen (o FORZAR=si)." >&2
    exit 1
  fi
fi
if systemctl --user show-environment >/dev/null 2>&1; then
  hacer systemctl --user disable --now icloud-drive-sesion.timer icloud-drive-refresco.timer \
        icloud-drive-estado.service icloud-drive.service 2>/dev/null || true
else
  nota "No hay sesión de systemd de usuario aquí: no se para nada."
fi
quitar "${UNIDADES_LISTA[@]/#/$UNIDADES/}"
# restos de activaciones antiguas
for d in "$UNIDADES/icloud-drive.service.wants"; do
  [[ -d "$d" ]] && { quitar "$d"/icloud-drive-*; hacer rmdir --ignore-fail-on-non-empty "$d"; }
done
systemctl --user show-environment >/dev/null 2>&1 && hacer systemctl --user daemon-reload

paso "Complementos de Dolphin, iconos y ruta de complementos"
quitar "$PLUGINS/kf6/overlayicon/icloudoverlay.so" "$PLUGINS/kf6/kfileitemaction/icloudacciones.so"
quitar "$ICONOS"/emblems/emblem-icloud-{nube,subiendo}.svg
quitar "$ICONOS"/actions/icloud-{descargar-ahora,eliminar-descarga,mantener-descargado}.svg
quitar "$ICONOS"/apps/icloud-drive.svg "$DATA/applications/icloud-drive-conectar.desktop"
quitar "$ENTORNO"

paso "Miniaturas en carpetas de red"
if [[ -e "$DATOS/puso-MaximumRemoteSize" ]]; then
  hacer kwriteconfig6 --file kdeglobals --group PreviewSettings --key MaximumRemoteSize --delete
  nota "quitado el valor que había puesto el instalador"
else
  nota "el valor no lo puso el instalador: se deja como está"
fi

paso "Programas"
if [[ -d "$DATOS" ]]; then hacer rm -rf -- "$DATOS"; [[ "$SECO" == si ]] || nota "quitado $DATOS"; fi

paso "Entrada de la barra de Dolphin"
if [[ "$SECO" == si ]]; then
  nota "[seco] python3 instalar/lugares.py quitar \"$MONTAJE\""
else
  python3 -I "$REPO/instalar/lugares.py" quitar "$MONTAJE"
fi

paso "Carpeta del montaje"
if mountpoint -q "$MONTAJE" 2>/dev/null; then
  nota "$MONTAJE sigue montado; no se toca."
elif [[ -d "$MONTAJE" ]]; then
  hacer rmdir --ignore-fail-on-non-empty -- "$MONTAJE"
fi

paso "Caché y estado"
# La caché puede guardar cambios que todavía no se subieron si el montaje se cortó a medias:
# por eso solo se borra si se pide.
if [[ "$BORRAR_CACHE" == si ]]; then
  [[ -d "$CACHE/rclone-icloud" ]] && hacer rm -rf -- "$CACHE/rclone-icloud"
else
  nota "Se deja la caché $CACHE/rclone-icloud (BORRAR_CACHE=si para quitarla)."
fi
[[ -d "$CACHE/icloud-drive-build" ]] && hacer rm -rf -- "$CACHE/icloud-drive-build"
if [[ "$BORRAR_ESTADO" == si ]]; then
  [[ -d "$STATE/icloud-drive" ]] && hacer rm -rf -- "$STATE/icloud-drive"
else
  nota "Se deja $STATE/icloud-drive (BORRAR_ESTADO=si para quitarlo)."
fi

paso "Listo"
nota "Cierra sesión y vuelve a entrar para que Dolphin deje de cargar los complementos."

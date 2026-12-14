#!/usr/bin/env bash
# Instala iCloud Drive para KDE en la cuenta del usuario que lo corre (sin sudo).
# Se puede correr las veces que haga falta: lo que ya está bien lo deja como está.
#
#   ./instalar.sh            instala
#   SECO=si ./instalar.sh    solo dice lo que haría, sin tocar nada
#
# Antes: las dependencias de INSTALAR.md y, para que monte, la conexión `icloud:` de rclone.
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
SECO="${SECO:-no}"
# SOLO_ESCRITORIO=si: iCloud Drive se monta solo con la sesión de escritorio (no al entrar por ssh) y se
# desmonta al cerrarla. Sin la variable se mantiene lo elegido la vez anterior; por defecto, no.
SOLO_ESCRITORIO_ANTES="$( [[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/icloud-drive/solo-escritorio" ]] && echo si || echo no)"
SOLO_ESCRITORIO="${SOLO_ESCRITORIO:-$SOLO_ESCRITORIO_ANTES}"

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
DATOS="$DATA/icloud-drive"                              # programas de estado, acciones y sesión
UNIDADES="$CONFIG/systemd/user"
PLUGINS="${PLUGINS:-$HOME/.local/lib/qt6/plugins}"      # complementos de Dolphin
ICONOS="$DATA/icons/hicolor/scalable"
ENTORNO="$CONFIG/environment.d/icloud-drive.conf"
MONTAJE="$HOME/iCloud Drive"
CONSTRUIR="${CONSTRUIR:-${XDG_CACHE_HOME:-$HOME/.cache}/icloud-drive-build}"
RCLONE_MINIMA="1.76.0"                                   # la versión con la que se probó
MINIATURAS_BYTES=20971520                                # 20 MB: tope de miniaturas en carpetas «de red»

UNIDADES_LISTA=(icloud-drive.service icloud-drive-estado.service icloud-drive-refresco.service
                icloud-drive-refresco.timer icloud-drive-sesion.service icloud-drive-sesion.timer)

paso() { printf '\n== %s\n' "$*"; }
nota() { printf '   %s\n' "$*"; }
hacer() {  # ejecuta, o en seco solo lo cuenta
  if [[ "$SECO" == si ]]; then printf '   [seco] %s\n' "$*"; else "$@"; fi
}
# mismo contenido (sin cmp: en Arch viene en diffutils, que no siempre está)
igual() { [[ -f "$2" ]] && [[ "$(sha256sum <"$1")" == "$(sha256sum <"$2")" ]]; }
# Escribe un archivo de forma atómica. Si el destino era un enlace (instalaciones antiguas enlazaban
# las unidades al repo), reemplaza el enlace en vez de escribir a través de él.
poner() {  # poner <modo> <destino>  (contenido por la entrada estándar)
  local modo="$1" destino="$2" tmp
  if [[ "$SECO" == si ]]; then
    tmp="$(mktemp)"; cat >"$tmp"
    if [[ -L "$destino" ]]; then printf '   [seco] cambiar el enlace %s por una copia\n' "$destino"
    elif igual "$tmp" "$destino"; then :   # ya está igual
    elif [[ -e "$destino" ]]; then printf '   [seco] actualizar %s\n' "$destino"
    else printf '   [seco] crear %s\n' "$destino"; fi
    rm -f "$tmp"
    return
  fi
  mkdir -p "$(dirname "$destino")"
  tmp="$(mktemp "$(dirname "$destino")/.icloud-drive.XXXXXX")"
  cat >"$tmp"
  chmod "$modo" "$tmp"
  if [[ ! -L "$destino" ]] && igual "$tmp" "$destino"; then
    rm -f "$tmp"; return
  fi
  mv -f "$tmp" "$destino"
  nota "puesto $destino"
}

[[ "$SECO" == si ]] && echo "Modo en seco: no se cambia nada."
if [[ "$DATOS" =~ [[:space:]] ]]; then
  echo "La carpeta de datos ($DATOS) tiene espacios; systemd no la acepta sin comillas. Aborto." >&2
  exit 1
fi

# ---------------------------------------------------------------------------------------------
paso "Comprobar dependencias"
faltan=()
declare -A PAQUETE=(
  [rclone]=rclone [fusermount3]=fuse3 [curl]=curl [python3]=python [notify-send]=libnotify
  [fuser]=psmisc [kdialog]=kdialog [qml6]=qt6-declarative [kreadconfig6]=kconfig [kwriteconfig6]=kconfig
  [cmake]=cmake [make]=make [g++]=gcc [systemctl]=systemd [mountpoint]=util-linux
)
for prog in "${!PAQUETE[@]}"; do
  command -v "$prog" >/dev/null 2>&1 || faltan+=("${PAQUETE[$prog]}")
done
# En Arch se pregunta a pacman por la lista entera de INSTALAR.md (incluye bibliotecas, como kirigami,
# que no tienen un programa que buscar) y se ofrece instalar lo que falte.
PAQUETES=(cmake make gcc qt6-base kio kcoreaddons kconfig rclone fuse3 python curl libnotify psmisc
          kdialog qt6-declarative kirigami dolphin)
if command -v pacman >/dev/null 2>&1; then
  mapfile -t faltan < <(pacman -T "${PAQUETES[@]}" || true)
fi
if ((${#faltan[@]})); then
  mapfile -t faltan < <(printf '%s\n' "${faltan[@]}" | sort -u)
  if [[ "$SECO" == si ]]; then
    nota "[seco] sudo pacman -S --needed ${faltan[*]}"
  elif command -v pacman >/dev/null 2>&1 && [[ -t 0 ]]; then
    echo "Faltan paquetes: ${faltan[*]}"
    read -rp "¿Instalarlos ahora con sudo pacman? [S/n] " r
    [[ "${r,,}" == n* ]] && { echo "Instálalos y vuelve a correr ./instalar.sh" >&2; exit 1; }
    sudo pacman -S --needed "${faltan[@]}"
  else
    echo "Faltan programas. En Arch: sudo pacman -S --needed ${faltan[*]}" >&2
    exit 1
  fi
fi
if command -v rclone >/dev/null 2>&1; then
  v="$(rclone version --config /dev/null 2>/dev/null | sed -n '1s/^rclone v\([0-9.]*\).*/\1/p')"
  if [[ -n "$v" && "$(printf '%s\n%s\n' "$RCLONE_MINIMA" "$v" | sort -V | head -1)" != "$RCLONE_MINIMA" ]]; then
    echo "rclone $v es más viejo que $RCLONE_MINIMA (la versión probada). Actualízalo." >&2
    [[ "$SECO" == si ]] || exit 1
  fi
  nota "rclone ${v:-?}"
fi

# ---------------------------------------------------------------------------------------------
paso "Compilar e instalar los complementos de Dolphin en $PLUGINS"
hacer cmake -S "$REPO/dolphin" -B "$CONSTRUIR" -DCMAKE_BUILD_TYPE=Release -DPLUGIN_DIR="$PLUGINS" --log-level=WARNING
hacer cmake --build "$CONSTRUIR" -j"$(nproc)"
hacer cmake --install "$CONSTRUIR"

# ---------------------------------------------------------------------------------------------
paso "Programas de estado, acciones y sesión en $DATOS"
for f in icloud_estado.py icloud_accion.py; do
  poner 755 "$DATOS/estado/$f" <"$REPO/estado/$f"
done
for f in icloud_sesion.sh icloud_conectar.sh; do
  poner 755 "$DATOS/sesion/$f" <"$REPO/sesion/$f"
done
poner 644 "$DATOS/sesion/conectar.qml" <"$REPO/sesion/conectar.qml"
# el lanzador de la ventana (le pone el icono) y su .desktop, que es de donde KDE saca ese icono
hacer cmake -S "$REPO/conectar" -B "$CONSTRUIR/conectar" -DCMAKE_BUILD_TYPE=Release -DDESTINO="$DATOS/sesion" --log-level=WARNING
hacer cmake --build "$CONSTRUIR/conectar" -j"$(nproc)"
hacer cmake --install "$CONSTRUIR/conectar"
sed "s#@DATOS@#$DATOS#g" "$REPO/sesion/icloud-drive-conectar.desktop" | poner 644 "$DATA/applications/icloud-drive-conectar.desktop"

paso "Iconos en $ICONOS"
for f in "$REPO"/iconos/emblem-*.svg; do poner 644 "$ICONOS/emblems/$(basename "$f")" <"$f"; done
for f in "$REPO"/iconos/icloud-{descargar-ahora,eliminar-descarga,mantener-descargado}.svg; do
  poner 644 "$ICONOS/actions/$(basename "$f")" <"$f"
done
poner 644 "$ICONOS/apps/icloud-drive.svg" <"$REPO/iconos/icloud-drive.svg"
# la barra de tareas guarda «no existe» para un icono que pidió antes de instalarlo: que recargue
hacer dbus-send --session --type=signal /KIconLoader org.kde.KIconLoader.iconChanged int32:0 || true

paso "Unidades de systemd en $UNIDADES"
if [[ "$SOLO_ESCRITORIO" == si ]]; then
  PARTE_DE=graphical-session.target; ARRANQUE=graphical-session.target
  nota "modo: solo con la sesión de escritorio"
  [[ "$SECO" == si ]] || { mkdir -p "$DATOS"; : >"$DATOS/solo-escritorio"; }
else
  PARTE_DE=""; ARRANQUE=default.target
  nota "modo: al entrar a la cuenta de cualquier forma (SOLO_ESCRITORIO=si para cambiarlo)"
  [[ "$SECO" == si ]] || rm -f "$DATOS/solo-escritorio"
fi
for u in "${UNIDADES_LISTA[@]}"; do
  sed -e "s#@DATOS@#$DATOS#g" -e "s#@PARTE_DE@#$PARTE_DE#g" -e "s#@ARRANQUE@#$ARRANQUE#g" "$REPO/systemd/$u" \
    | poner 644 "$UNIDADES/$u"
done

paso "Ruta de los complementos para la sesión gráfica ($ENTORNO)"
# añade la carpeta sin quitar otras que ya hubiera en QT_PLUGIN_PATH
printf 'QT_PLUGIN_PATH=%s${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}\n' "$PLUGINS" | poner 644 "$ENTORNO"

paso "Miniaturas en carpetas de red (kdeglobals → [PreviewSettings] MaximumRemoteSize)"
# KDE trata el montaje como «lento» y por defecto no hace miniaturas ahí (tope 0).
actual="$(kreadconfig6 --file kdeglobals --group PreviewSettings --key MaximumRemoteSize 2>/dev/null || true)"
if [[ -z "$actual" ]]; then
  hacer kwriteconfig6 --file kdeglobals --group PreviewSettings --key MaximumRemoteSize "$MINIATURAS_BYTES"
  # marca para que desinstalar.sh sepa que el valor lo puso este instalador
  [[ "$SECO" == si ]] || { mkdir -p "$DATOS"; : >"$DATOS/puso-MaximumRemoteSize"; }
  nota "tope de miniaturas: $MINIATURAS_BYTES bytes (vale para todas las carpetas de red)"
else
  nota "ya tenía un valor ($actual); no se cambia"
fi

paso "Carpetas"
hacer mkdir -p "$MONTAJE"
# cerradas a otros usuarios: el registro y el estado muestran los nombres de los archivos de iCloud,
# y en la carpeta de rclone va la sesión con Apple
hacer install -d -m 700 "$STATE/icloud-drive" "$CONFIG/rclone"

paso "Entrada «iCloud Drive» en la barra de Dolphin"
if [[ "$SECO" == si ]]; then
  nota "[seco] python3 instalar/lugares.py añadir \"$MONTAJE\" \"iCloud Drive\""
else
  python3 -I "$REPO/instalar/lugares.py" añadir "$MONTAJE" "iCloud Drive"
fi

# ---------------------------------------------------------------------------------------------
paso "Servicios"
if ! systemctl --user show-environment >/dev/null 2>&1; then
  nota "No hay sesión de systemd de usuario aquí: no se activa nada."
  nota "En tu sesión normal: systemctl --user daemon-reload"
  nota "  systemctl --user reenable icloud-drive.service icloud-drive-estado.service icloud-drive-refresco.timer icloud-drive-sesion.timer"
else
  hacer systemctl --user daemon-reload
  hacer systemctl --user reenable icloud-drive.service icloud-drive-estado.service \
        icloud-drive-refresco.timer icloud-drive-sesion.timer
  if rclone listremotes 2>/dev/null | grep -qx 'icloud:'; then
    hacer systemctl --user start icloud-drive.service
    hacer systemctl --user restart icloud-drive-estado.service   # toma el programa recién copiado
    hacer systemctl --user start icloud-drive-refresco.timer icloud-drive-sesion.timer
    nota "Si el montaje ya corría, los cambios de su unidad se aplican con:"
    nota "  systemctl --user restart icloud-drive.service"
    # Archivo vacío .Trash-<uid> en la raíz: impide que KDE cree su papelera DENTRO de iCloud.
    papelera="$MONTAJE/.Trash-$(id -u)"
    if [[ "$SECO" != si ]] && mountpoint -q "$MONTAJE" && [[ ! -e "$papelera" ]]; then
      : >"$papelera" && nota "creado $papelera (bloquea la papelera de KDE en iCloud)"
    fi
  else
    nota "Falta conectar con Apple: abre «Conectar iCloud Drive» en el menú de aplicaciones"
    nota "  (o $DATOS/sesion/icloud_conectar.sh). Al terminar, monta la carpeta solo."
  fi
fi

paso "Listo"
nota "Cierra sesión y vuelve a entrar para que Dolphin cargue los emblemas y el clic derecho."

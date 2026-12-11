#!/usr/bin/env bash
# Conecta (o renueva) iCloud Drive con ventanas en vez de la terminal.
# La ventana es conectar.qml (correo + contraseña juntos; código en 6 cuadritos). Por debajo usa el
# modo por pasos de rclone (--non-interactive): rclone devuelve cada pregunta como JSON y aquí se
# contesta con una ventana.
#
#   icloud_conectar.sh             conectar o renovar de verdad
#   SIMULAR=si icloud_conectar.sh  solo enseña las ventanas; acepta cualquier cosa y no toca rclone
set -euo pipefail

AQUI="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
REMOTO=icloud
TITULO="iCloud Drive"
SIMULAR="${SIMULAR:-no}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/icloud-drive"
# El lanzador propio pone el icono de iCloud a la ventana; sin él (p. ej. desde el repo antes de
# instalar) se usa el runtime `qml` de Qt: funciona igual, con el logo de Qt.
if [[ -x "$AQUI/icloud-drive-conectar" ]]; then
  LANZAR=("$AQUI/icloud-drive-conectar")
else
  LANZAR=("$(command -v qml6 || command -v qml || echo /usr/lib/qt6/bin/qml)" "$AQUI/conectar.qml")
fi

# Archivo privado donde la ventana deja lo tecleado; se borra siempre al salir.
salida_ventana="$(mktemp -p "${XDG_RUNTIME_DIR:-/tmp}" icloud-conectar.XXXXXX)"
trap 'rm -f "$salida_ventana"' EXIT

json() { python3 -I -c 'import json,sys; d=json.load(sys.stdin); v=eval(sys.argv[1]); print("" if v is None else v)' "$1"; }

# ventana <paso> [correo] [avisos si|no] → deja el JSON en $salida_ventana; cancelar = salida distinta de 0
ventana() {
  : >"$salida_ventana"
  QML_XHR_ALLOW_FILE_WRITE=1 "${LANZAR[@]}" -- "$1" "$salida_ventana" "${2:-}" "${3:-}" 2>/dev/null
  [[ -s "$salida_ventana" ]]   # cerrar con la X sale bien pero sin datos: cuenta como cancelar
}

guardado="$(rclone config show "$REMOTO" 2>/dev/null | sed -n 's/^apple_id = //p' || true)"
AVISOS=icloud-drive-sesion.timer   # el que lanza el aviso «Renovar ahora»
if systemctl --user is-enabled --quiet "$AVISOS" 2>/dev/null; then avisos_antes=si; else avisos_antes=no; fi
ventana login "$guardado" "$avisos_antes" || exit 0
correo="$(json 'd["correo"]' <"$salida_ventana")"
clave="$(json 'd["clave"]' <"$salida_ventana")"
avisos="$(json '"si" if d.get("avisos", True) else "no"' <"$salida_ventana")"
if [[ "$avisos" != "$avisos_antes" ]]; then
  if [[ "$SIMULAR" == si ]]; then :   # en simulación no se toca nada
  elif [[ "$avisos" == si ]]; then systemctl --user enable --now "$AVISOS"
  else systemctl --user disable --now "$AVISOS"; fi
fi

if [[ "$SIMULAR" == si ]]; then
  ventana codigo || exit 0
  notify-send -a "$TITULO" -i icloud-drive "iCloud Drive conectado (simulación)" "No se cambió nada (avisos: $avisos_antes → $avisos)."
  exit 0
fi

# shortcut: la contraseña (ofuscada, no cifrada) pasa un instante por los argumentos de rclone,
# visible para otros procesos del mismo equipo; si se comparte la máquina, pasarla por archivo temporal.
oculta="$(printf '%s' "$clave" | rclone obscure -)"
unset clave
if rclone listremotes | grep -qx "$REMOTO:"; then accion=update; else accion=create; fi
args=("$REMOTO")
[[ "$accion" == create ]] && args+=(iclouddrive)
resp="$(rclone config "$accion" "${args[@]}" apple_id="$correo" password="$oculta" --no-obscure --non-interactive 2>&1)" || true

# Mientras rclone devuelva una pregunta, se la hacemos a Manuel en una ventana.
for _ in 1 2 3 4 5; do
  estado="$(json 'd.get("State")' <<<"$resp" 2>/dev/null || true)"
  error="$(json 'd.get("Error")' <<<"$resp" 2>/dev/null || true)"
  [[ -n "$error" ]] && { kdialog --title "$TITULO" --error "Apple no aceptó los datos:

$error"; exit 1; }
  [[ -z "$estado" ]] && break
  nombre="$(json '(d.get("Option") or {}).get("Name")' <<<"$resp")"
  if [[ "$nombre" == *2fa* ]]; then
    ventana codigo || exit 0
    respuesta="$(json 'd["codigo"]' <"$salida_ventana")"
  else  # una pregunta que no esperábamos: ventana sencilla con el texto de rclone
    pregunta="$(json '(d.get("Option") or {}).get("Help")' <<<"$resp")"
    respuesta="$(kdialog --title "$TITULO" --inputbox "$pregunta")" || exit 0
  fi
  resp="$(rclone config update "$REMOTO" password="$oculta" --no-obscure --continue \
          --state "$estado" --result "$respuesta" --non-interactive 2>&1)" || true
done

if ! rclone lsd "$REMOTO:" --max-depth 1 >/dev/null 2>&1; then
  kdialog --title "$TITULO" --error "No se pudo entrar en iCloud Drive. Prueba desde la terminal: rclone config reconnect $REMOTO:"
  exit 1
fi
mkdir -p "$STATE" && date +%F >"$STATE/sesion-desde"
# Deja todo en marcha (en una máquina recién instalada el montaje aún no corre). Si se conecta desde
# el repo antes de instalar, no hay unidades: no se hace nada y el instalador lo arranca después.
if systemctl --user cat icloud-drive.service >/dev/null 2>&1; then
  systemctl --user restart icloud-drive.service   # toma la sesión nueva
  systemctl --user start icloud-drive-refresco.timer
  if systemctl --user is-enabled --quiet "$AVISOS"; then systemctl --user start "$AVISOS"; fi
  # archivo vacío .Trash-<uid> en la raíz: impide que KDE cree su papelera DENTRO de iCloud
  montaje="$HOME/iCloud Drive"
  for _ in $(seq 20); do mountpoint -q "$montaje" && break; sleep 0.5; done
  if mountpoint -q "$montaje" && [[ ! -e "$montaje/.Trash-$(id -u)" ]]; then : >"$montaje/.Trash-$(id -u)"; fi
fi
notify-send -a "$TITULO" -i icloud-drive "iCloud Drive conectado" "La sesión dura 30 días; te avisaremos antes."

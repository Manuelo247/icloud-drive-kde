#!/usr/bin/env bash
# Avisa antes de que caduque la sesión de iCloud Drive (Apple la da por 30 días) o cuando ya falló.
# Lo lanza un temporizador cada 6 h. Con --renovar abre la ventana para iniciar sesión de nuevo.
set -u
ESTADO="${XDG_STATE_HOME:-$HOME/.local/state}/icloud-drive"
DESDE="$ESTADO/sesion-desde"          # fecha (AAAA-MM-DD) del último inicio de sesión
LOG="$ESTADO/rclone.log"
AVISAR_DESDE_DIA=25
YO="$(readlink -f "$0")"

# la ventana de conexión apunta la fecha nueva, reinicia el montaje y avisa al terminar
renovar() { "$(dirname "$YO")/icloud_conectar.sh"; }

if [[ "${1:-}" == "--renovar" ]]; then renovar; exit 0; fi

mkdir -p "$ESTADO"
[[ -s "$DESDE" ]] || date +%F > "$DESDE"
dias=$(( ( $(date +%s) - $(date -d "$(cat "$DESDE")" +%s) ) / 86400 ))

# ¿falló ya? errores de autenticación en las últimas 6 h del registro del montaje
fallo=0
if [[ -f "$LOG" ]]; then
  desde=$(date -d '6 hours ago' '+%Y/%m/%d %H:%M')
  if awk -v d="$desde" 'substr($0,1,16) >= d' "$LOG" \
     | grep -qiE 'ERROR.*(PCS cookies|unauthori[sz]ed|authenticat|trust token|status code 4(01|21)|2fa)'; then
    fallo=1
  fi
fi

if (( fallo )); then
  titulo="iCloud Drive se desconectó"
  texto="La sesión con Apple caducó o fue rechazada. Los archivos no se suben ni se bajan hasta renovarla."
elif (( dias >= AVISAR_DESDE_DIA )); then
  quedan=$(( 30 - dias )); (( quedan < 0 )) && quedan=0
  titulo="La sesión de iCloud Drive caduca pronto"
  texto="Quedan unos $quedan días. Renuévala para que no se corte."
else
  exit 0
fi

accion=$(notify-send -a "iCloud Drive" -i icloud-drive -u critical \
  --action=renovar="Renovar ahora" --wait "$titulo" "$texto")
[[ "$accion" == "renovar" ]] && "$YO" --renovar
exit 0

#!/usr/bin/env bash
# compas.sh ORDEN: el compás que suena, de lo que escribe SuperDirt en ESTUDIO_COMPAS («ciclo cps latencia» en cada
# compás nuevo; un ciclo es un compás) y de la cabecera de la canción (cabecera.awk).
#
#   ahora              el ciclo que suena ahora («ciclo cps último», el ciclo con decimales y el último apuntado) o
#                      nada si no suena (sin fichero o sin compás nuevo en más de dos compases)
#   linea [CANCIÓN]    una línea: compás (desde 0, como las cabeceras), tempo y sección (y cuánto falta para la
#                      siguiente); la canción, la última que se ha tocado («cancion» en la carpeta de datos del
#                      plato, la escribe .#tocar) o la que se le diga
#   pane [CANCIÓN]     la línea, cada medio segundo (el pane del compás de nix run .#ide)
set -uo pipefail
: "${ESTUDIO_CABECERA:?se lanza con nix run .#ide o .#grabar}"
raiz=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
datos="${ESTUDIO_DATA:-$raiz/.data}"
fichero="${ESTUDIO_COMPAS:-$datos/compas}"

ahora() {
  [ -s "$fichero" ] || return 1
  local m
  m=$(stat -c %.3Y "$fichero" 2>/dev/null) || return 1
  awk -v m="$m" -v t="$(date +%s.%N)" '
    NR == 1 && $2 > 0 {
      # La latencia, entre 0 y 2 s: un mensaje sin hora (no de Tidal) puede traer cualquier cosa.
      l = $3 + 0; if (l < 0) l = 0; if (l > 2) l = 2
      c = $1 + (t - (m + l)) * $2
      if (t - m > 2 / $2 + l + 1) exit 1
      printf "%.3f %s %s\n", c, $2, $1; ok = 1
    }
    END { exit !ok }' "$fichero"
}

linea() {
  local cancion=${1:-} cab a c cps
  [ -z "$cancion" ] && [ -f "$datos/cancion" ] && cancion=$(cat "$datos/cancion")
  cab=""; [ -n "$cancion" ] && [ -f "$cancion" ] && cab=$(awk -f "$ESTUDIO_CABECERA" "$cancion")
  if ! a=$(ahora); then
    echo "compás: parado${cancion:+ ($(basename "$cancion"))}"; return 0
  fi
  read -r c cps _ <<< "$a"
  awk -v c="$c" -v cps="$cps" -v nombre="$(basename "${cancion:-}")" '
    $1 == "total" { total = $2 } $1 == "bpm" { bpm = $2 }
    $1 == "seccion" { n++; a[n] = $2; b[n] = $3; s = $0; sub(/^seccion [0-9]+ [0-9]+ /, "", s); nom[n] = s }
    END {
      k = int(c); if (c < 0) k = 0
      printf "compás %d", k
      if (total) printf "/%d", total
      printf " · %g BPM", (bpm != "" ? bpm : cps * 240)
      for (i = 1; i <= n; i++) if (k >= a[i] && k <= b[i]) {
        printf " · %s (%d-%d)", nom[i], a[i], b[i]
        if (i < n) printf " · en %d: %s", b[i] + 1 - k, nom[i + 1]
      }
      if (total && k >= total) printf " · fin"
      if (nombre != "") printf " · %s", nombre
      printf "\n"
    }' <<< "$cab"
}

case "${1:-}" in
  ahora) ahora ;;
  linea) linea "${2:-}" ;;
  pane)
    while true; do printf '\033[H\033[2J%s' "$(linea "${2:-}")"; sleep 0.5; done ;;
  *) echo "uso: compas.sh ahora | linea [CANCIÓN] | pane [CANCIÓN]" >&2; exit 2 ;;
esac

#!/usr/bin/env bash
# compas.sh ORDEN: el compás que suena, de lo que escribe SuperDirt en ESTUDIO_COMPAS («ciclo cps latencia» en cada
# compás nuevo; un ciclo es un compás) y de la cabecera de la canción (cabecera.awk).
#
#   ahora              el ciclo que suena ahora («ciclo cps último», el ciclo con decimales y el último apuntado) o
#                      nada si no suena (sin fichero o sin compás nuevo en más de dos compases)
#   hasta N [DESDE]    espera al final del compás N-1 de una canción que empieza en DESDE (ver hasta())
#   linea [CANCIÓN]    una línea: compás (desde 0, como las cabeceras), tempo y sección (y cuánto falta para la
#                      siguiente); la canción, la última que se ha tocado («cancion» en la carpeta de datos del
#                      plato, la escribe .#tocar) o la que se le diga
#   estado [CANCIÓN]   el panel del directo: la hora, el tempo, el compás y las capas (ver estado())
#   pane [CANCIÓN]     la línea, cada medio segundo
#   pane-estado [CANCIÓN]   el panel, cada segundo (el pane del compás de nix run .#ide)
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

# estado [CANCIÓN]: el panel del directo, en pocas líneas para que se lean en 720p: la hora, el tempo y el compás; y
# las capas en solo (◆), en mute (○) y las que suenan (●), por ese orden y 10 como mucho («+N más»). Las capas,
# de «capas» en la carpeta de datos (lo escribe el Tidal del panel de .#dev, boot-tidal.ghci); las que callan no
# salen. El ancho, ESTUDIO_ANCHO (si no, el de la terminal).
estado() {
  local cancion=${1:-} cab bpm k="" a c cps
  [ -z "$cancion" ] && [ -f "$datos/cancion" ] && cancion=$(cat "$datos/cancion")
  cab=""; [ -n "$cancion" ] && [ -f "$cancion" ] && cab=$(awk -f "$ESTUDIO_CABECERA" "$cancion")
  if a=$(ahora); then
    read -r c cps _ <<< "$a"
    bpm=$(awk -v cps="$cps" '$1 == "bpm" { b = $2 } END { printf "%g", (b != "" ? b : cps * 240) }' <<< "$cab")
    k=$(awk -v c="$c" 'BEGIN { printf "%d", (c < 0 ? 0 : int(c)) }')
    # Y la sección de la cabecera, si la hay y cabe en la línea.
    awk -v k="$k" -v l="$(date +%H:%M) · $bpm BPM · compás $k" -v ancho="${ESTUDIO_ANCHO:-$(tput cols 2>/dev/null || echo 60)}" '
      $1 == "seccion" && k >= $2 && k <= $3 { s = $0; sub(/^seccion [0-9]+ [0-9]+ /, "", s) }
      END { if (s != "" && length(l " · " s) <= ancho) l = l " · " s; print l }' <<< "$cab"
  else
    echo "$(date +%H:%M) · parado"
  fi
  [ -s "$datos/capas" ] || return 0
  awk -F '\t' -v ancho="${ESTUDIO_ANCHO:-$(tput cols 2>/dev/null || echo 60)}" '
    $2 == "solo" { s[++ns] = "◆ " $1 } $2 == "suena" { o[++no] = "● " $1 } $2 == "mute" { m[++nm] = "○ " $1 }
    END {
      for (i = 1; i <= ns; i++) t[++n] = s[i]
      for (i = 1; i <= nm; i++) t[++n] = m[i]
      for (i = 1; i <= no; i++) t[++n] = o[i]
      max = (n > 10 ? 9 : n)
      for (i = 1; i <= max; i++) {
        if (l != "" && length(l) + 3 + length(t[i]) > ancho) { print l; l = "" }
        l = (l == "" ? t[i] : l "   " t[i])
      }
      if (n > max) {
        x = "+" (n - max) " más"
        if (length(l) + 3 + length(x) > ancho) { print l; l = x } else l = l "   " x
      }
      if (l != "") print l
    }' "$datos/capas"
}

# hasta N [DESDE]: espera a que acabe el compás N-1 (el último de una canción de N compases) de una canción que empieza
# en el compás DESDE (0 si no se dice; lo pone quien la toca, con resetCycles o setCycle). Hasta que no se apunta un
# compás de [DESDE, DESDE+1), lo que suena es lo de antes y no cuenta. Sale con 1 si en ESTUDIO_COMPAS_ESPERA segundos
# (30) no suena ni un compás de la canción.
hasta() {
  local total=$1 desde=${2:-0} limite fin="" empezada="" a c cps ultimo t
  limite=$((SECONDS + ${ESTUDIO_COMPAS_ESPERA:-30}))
  while true; do
    t=$(date +%s.%N)
    if a=$(ahora); then
      read -r c cps ultimo <<< "$a"
      awk -v c="$ultimo" -v d="$desde" 'BEGIN { exit !(c >= d && c < d + 1) }' && empezada=1
      [ -z "$empezada" ] ||
        fin=$(awk -v t="$t" -v c="$c" -v cps="$cps" -v n="$total" 'BEGIN { printf "%.3f", t + (n - c) / cps }')
    fi
    if [ -z "$fin" ]; then
      [ "$SECONDS" -lt "$limite" ] || return 1
    elif awk -v t="$t" -v f="$fin" 'BEGIN { exit !(t >= f) }'; then
      return 0
    fi
    sleep 0.2
  done
}

case "${1:-}" in
  ahora) ahora ;;
  hasta)
    [[ ${2:-} =~ ^[0-9]+$ ]] && [[ ${3:-0} =~ ^[0-9]+$ ]] || { echo "uso: compas.sh hasta N [DESDE]" >&2; exit 2; }
    hasta "$2" "${3:-0}" ;;
  linea) linea "${2:-}" ;;
  estado) estado "${2:-}" ;;
  pane)
    while true; do printf '\033[H\033[2J%s' "$(linea "${2:-}")"; sleep 0.5; done ;;
  pane-estado)
    while true; do printf '\033[H\033[2J%s' "$(estado "${2:-}")"; sleep 1; done ;;
  *) echo "uso: compas.sh ahora | hasta N [DESDE] | linea | estado | pane | pane-estado [CANCIÓN]" >&2; exit 2 ;;
esac

#!/usr/bin/env bash
# teclado.sh [CAPA]: un teclado MIDI enchufado solo a una capa de Surge XT (por defecto, la primera de «instrumentos»).
# Es «nix run .#teclado [-- CAPA]». Busca el teclado entre los puertos MIDI de salida (los que el puente de ALSA pone
# en PipeWire o, con un JACK de verdad, a2jmidid), lo enlaza solo a CAPA:events-in (con el sufijo del plato) y, al
# salir (Ctrl+C), quita ese enlace y nada más. Si el teclado se desenchufa y se vuelve a enchufar, lo enlaza otra vez.
#
#   ESTUDIO_TECLADO   un trozo del nombre del puerto, para elegir entre varios teclados (sin él, el primero)
#
# Para la prueba (checks.teclado), sin audio ni MIDI: «teclado.sh --elegir» lee una lista de puertos por la entrada y
# dice el del teclado; «teclado.sh --enlace CAPA» lee la lista y dice «ORIGEN -> DESTINO».
# Sale con 1 si no hay teclado y con 2 si la capa no existe.
set -uo pipefail
: "${ESTUDIO_INSTRUMENTOS:?se lanza con nix run .#teclado}"
instrumentos=instrumentos; [ -f "$instrumentos" ] || instrumentos=$ESTUDIO_INSTRUMENTOS

# De una lista de puertos de salida (pw-link -o o jack_lsp), los de un teclado: puertos MIDI que vienen de ALSA
# («Midi-Bridge:CLIENTE:(capture_N) PUERTO» en PipeWire, «a2j:CLIENTE [N] (capture): PUERTO» con a2jmidid), sin el
# «Midi Through» (el eco de ALSA) ni el MIDI de SuperDirt (SuperCollider), que ya va a las capas por su tabla.
teclados() {
  grep -E '^(Midi-Bridge:.*:\(capture_[0-9]+\)|a2j:.* \(capture\): )' |
    grep -viE '^(Midi-Bridge|a2j):(Midi Through|SuperCollider)' |
    grep -iF -- "${ESTUDIO_TECLADO:-}"
}
elegir() { teclados | head -n 1; }
# La capa: una de las «capa» de instrumentos; sin decirla, la primera.
capa_de() {
  local c=${1:-}
  if [ -z "$c" ]; then awk '$1 == "capa" { print $2; exit }' "$instrumentos"; return; fi
  awk -v c="$c" '$1 == "capa" && $2 == c { print c; f = 1 } END { exit !f }' "$instrumentos"
}
destino_de() { echo "$1${ESTUDIO_SUFIJO:-}:events-in"; }
capa_o_sale() {
  capa=$(capa_de "${1:-}") && [ -n "$capa" ] || {
    echo "teclado: la capa «${1:-}» no está en $instrumentos (las capas: $(awk '$1 == "capa" { printf "%s ", $2 }' "$instrumentos"))" >&2
    exit 2
  }
}

case "${1:-}" in
  --elegir) p=$(elegir); [ -n "$p" ] || exit 1; echo "$p"; exit 0 ;;
  --enlace)
    capa_o_sale "${2:-}"
    p=$(elegir); [ -n "$p" ] || exit 1
    echo "$p -> $(destino_de "$capa")"; exit 0 ;;
  -*) echo "uso: nix run .#teclado [-- CAPA]" >&2; exit 2 ;;
esac

capa_o_sale "${1:-}"
destino=$(destino_de "$capa")
# (ESTUDIO_TECLADO_PWLINK: otro pw-link; checks.teclado pone uno de mentira que apunta lo que se le pide.)
pwlink=${ESTUDIO_TECLADO_PWLINK:-pw-link}
puertos() {
  if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then "$pwlink" -o 2>/dev/null; else jack_lsp 2>/dev/null; fi
}
enlaza() { if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then "$pwlink" "$1" "$2"; else jack_connect "$1" "$2"; fi; }
desenlaza() { if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then "$pwlink" -d "$1" "$2"; else jack_disconnect "$1" "$2"; fi; }
origen=$(puertos | elegir)
if [ -z "$origen" ]; then
  echo "teclado: no hay ningún teclado MIDI (enchúfalo; ${ESTUDIO_TECLADO:+con «$ESTUDIO_TECLADO» en el nombre; }VMPK, de nix run .#piano, también vale)" >&2
  exit 1
fi
enlazado=""
# shellcheck disable=SC2329
para() { [ -z "$enlazado" ] || desenlaza "$enlazado" "$destino" >/dev/null 2>&1; echo "teclado: desenchufado de $capa" >&2; }
trap para EXIT
trap 'exit 0' INT TERM
echo "teclado: «$origen» -> $destino (Ctrl+C para soltarlo)" >&2
# Cada 2 s, el enlace otra vez (si ya está, no cambia nada): así vuelve solo si el teclado o la capa se reinician.
while true; do
  origen=$(puertos | elegir)
  if [ -n "$origen" ] && enlaza "$origen" "$destino" >/dev/null 2>&1 || [ "$origen" = "$enlazado" ]; then
    [ -z "$origen" ] || [ "$origen" = "$enlazado" ] || { echo "teclado: enlazado «$origen»" >&2; enlazado=$origen; }
  fi
  sleep 2
done

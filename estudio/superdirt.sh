#!/usr/bin/env bash
# superdirt.sh: sclang con SuperDirt (superdirt.scd), sin pantalla y sin la configuración de SuperCollider de nadie.
#
# ESTUDIO_AUDIO elige por dónde sale el sonido:
#   pw-jack  (por defecto) el JACK de PipeWire, el de un escritorio Linux de hoy;
#   jack     el JACK que diga el entorno (JACK_DEFAULT_SERVER, LD_LIBRARY_PATH): lo usa test.sh con uno de mentira.
# Lo demás (puertos, muestras), en superdirt.scd. El plato (los puertos, la carpeta de datos y el nombre en JACK), de
# estudio/plato.sh (lo carga el envoltorio de Nix). Necesita ESTUDIO_SCLANG_CONF y ESTUDIO_ARRANQUE (los pone Nix).
set -euo pipefail
: "${ESTUDIO_SCLANG_CONF:?se lanza con nix run .#dev}" "${ESTUDIO_ARRANQUE:?se lanza con nix run .#dev}"

# Sin pantalla: con las clases de sc3-plugins, sclang revienta al iniciar Qt si no hay (por ssh, en un panel).
export QT_QPA_PLATFORM=offscreen
# Las extensiones y el startup.scd del usuario no entran: el estudio es el del proyecto, el mismo en cada máquina.
estado="${ESTUDIO_ESTADO:-$ESTUDIO_DATA/supercollider}"
mkdir -p "$estado/config" "$estado/datos"
export XDG_CONFIG_HOME="$estado/config" XDG_DATA_HOME="$estado/datos"
export ESTUDIO_MUESTRAS="${ESTUDIO_MUESTRAS:-$PWD/samples}"
# El compás que suena (lo escribe superdirt.scd en cada compás nuevo; lo leen el pane del compás y .#grabar).
export ESTUDIO_COMPAS="${ESTUDIO_COMPAS:-$ESTUDIO_DATA/compas}"
# Las capas de Surge XT: las del proyecto (instrumentos en la raíz) o las de la semilla.
[ ! -f instrumentos ] || export ESTUDIO_INSTRUMENTOS="$PWD/instrumentos"

# Con PipeWire, SuperCollider se enchufa al arrancar a «system:playback_1» y «_2», que en una tarjeta de más de dos
# canales pueden ser FL y LFE. Se le dicen los dos de verdad: FL y FR de la salida por defecto.
if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ] && [ -z "${SC_JACK_DEFAULT_OUTPUTS:-}" ]; then
  desc=$(pactl -f json list sinks 2>/dev/null | jq -r --arg d "$(pactl get-default-sink 2>/dev/null)" \
    '.[] | select(.name == $d) | .description' 2>/dev/null || true)
  salidas=$(pw-jack jack_lsp 2>/dev/null | grep -F "${desc:-sin salida}:" |
    awk '/:playback_FL$/ && !l { l = $0 } /:playback_FR$/ && !r { r = $0 } END { if (l != "" && r != "") print l "," r }')
  [ -z "$salidas" ] || export SC_JACK_DEFAULT_OUTPUTS="$salidas"
fi

# La frecuencia (ESTUDIO_TASA, 96000; 0, la que tenga el audio): con JACK, scsynth va a la del servidor (el grafo de
# PipeWire) y superdirt.scd dice al arrancar la que ha salido, con un aviso si no es ESTUDIO_TASA. Con
# ESTUDIO_PIDE_TASA=1, además se la pide a PipeWire (node.rate: una sugerencia, no la fuerza): si el audio está parado,
# el grafo arranca a esa; si ya suena otra cosa a otra frecuencia, no la cambia. Va aparte porque mueve el grafo de todo
# el ordenador: lo decide quien es dueño de la máquina.
export ESTUDIO_TASA="${ESTUDIO_TASA:-96000}"
if [ "${ESTUDIO_PIDE_TASA:-}" = 1 ] && [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ] && [ "$ESTUDIO_TASA" != 0 ] &&
  [ -z "${PIPEWIRE_RATE:-}" ]; then
  export PIPEWIRE_RATE="1/$ESTUDIO_TASA"
fi

# El PID de sclang (este proceso: pw-jack y sclang lo heredan con exec): con él, el rack encuentra el cliente MIDI de
# ALSA de este SuperDirt, que siempre se llama «SuperCollider» (con dos estudios a la vez, hay dos).
echo $$ > "$estado/sclang.pid"

case "${ESTUDIO_AUDIO:-pw-jack}" in
  pw-jack) exec pw-jack sclang -l "$ESTUDIO_SCLANG_CONF" "$ESTUDIO_ARRANQUE" ;;
  jack) exec sclang -l "$ESTUDIO_SCLANG_CONF" "$ESTUDIO_ARRANQUE" ;;
  *) echo "superdirt: ESTUDIO_AUDIO=$ESTUDIO_AUDIO no existe (pw-jack o jack)" >&2; exit 2 ;;
esac

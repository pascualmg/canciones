#!/usr/bin/env bash
# superdirt.sh: sclang con SuperDirt (superdirt.scd), sin pantalla y sin la configuración de SuperCollider de nadie.
#
# ESTUDIO_AUDIO elige por dónde sale el sonido:
#   pw-jack  (por defecto) el JACK de PipeWire, el de un escritorio Linux de hoy;
#   jack     el JACK que diga el entorno (JACK_DEFAULT_SERVER, LD_LIBRARY_PATH): lo usa test.sh con uno de mentira.
# Lo demás (puertos, muestras), en superdirt.scd. Necesita ESTUDIO_SCLANG_CONF y ESTUDIO_ARRANQUE (los pone Nix).
set -euo pipefail
: "${ESTUDIO_SCLANG_CONF:?se lanza con nix run .#dev}" "${ESTUDIO_ARRANQUE:?se lanza con nix run .#dev}"

# Sin pantalla: con las clases de sc3-plugins, sclang revienta al iniciar Qt si no hay (por ssh, en un panel).
export QT_QPA_PLATFORM=offscreen
# Las extensiones y el startup.scd del usuario no entran: el estudio es el del proyecto, el mismo en cada máquina.
estado="${ESTUDIO_ESTADO:-$PWD/.data/supercollider}"
mkdir -p "$estado/config" "$estado/datos"
export XDG_CONFIG_HOME="$estado/config" XDG_DATA_HOME="$estado/datos"
export ESTUDIO_MUESTRAS="${ESTUDIO_MUESTRAS:-$PWD/samples}"
# Las capas de Surge XT: las del proyecto (instrumentos en la raíz) o las de la semilla.
[ ! -f instrumentos ] || export ESTUDIO_INSTRUMENTOS="$PWD/instrumentos"

case "${ESTUDIO_AUDIO:-pw-jack}" in
  pw-jack) exec pw-jack sclang -l "$ESTUDIO_SCLANG_CONF" "$ESTUDIO_ARRANQUE" ;;
  jack) exec sclang -l "$ESTUDIO_SCLANG_CONF" "$ESTUDIO_ARRANQUE" ;;
  *) echo "superdirt: ESTUDIO_AUDIO=$ESTUDIO_AUDIO no existe (pw-jack o jack)" >&2; exit 2 ;;
esac

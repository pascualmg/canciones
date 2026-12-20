#!/usr/bin/env bash
# tocar.sh CANCIÓN.tidal | --parar: manda una canción entera al Tidal del panel de «nix run .#dev», sentencia a
# sentencia (trocear.awk), escribiendo en .data/tidal.in, que ese Tidal lee. No toca el teclado de nadie: lo usan un
# agente o una terminal mientras el humano mira el panel. --parar manda «hush».
set -euo pipefail
: "${ESTUDIO_TROCEAR:?se lanza con nix run .#tocar}"
raiz=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
entrada="${ESTUDIO_TIDAL_IN:-${ESTUDIO_DATA:-$raiz/.data}/tidal.in}"
[ $# -eq 1 ] || { echo "uso: nix run .#tocar -- CANCIÓN.tidal | --parar" >&2; exit 2; }
[ -e "$entrada" ] || { echo "tocar: no hay $entrada: levanta antes el estudio con nix run .#dev" >&2; exit 3; }
if [ "$1" = --parar ]; then
  echo hush >>"$entrada"
else
  [ -f "$1" ] || { echo "tocar: $1 no existe" >&2; exit 2; }
  # La canción que suena, para el pane del compás (nix run .#ide).
  realpath "$1" >"$(dirname "$entrada")/cancion"
  awk -f "$ESTUDIO_TROCEAR" "$1" >>"$entrada"
fi

#!/usr/bin/env bash
# rec.sh FICHERO.wav: graba lo que suena (el monitor de la salida por defecto de PipeWire) hasta Ctrl+C.
# Es «nix run .#rec -- FICHERO.wav». Graba todo lo que suene en la máquina, no solo SuperDirt.
set -euo pipefail
[ $# -eq 1 ] && [ -n "$1" ] || { echo "uso: nix run .#rec -- FICHERO.wav (Ctrl+C para parar)" >&2; exit 2; }
monitor="$(pactl get-default-sink).monitor"
echo "rec: grabando $monitor en $1 (Ctrl+C para parar)" >&2
exec pw-record --target "$monitor" "$1"

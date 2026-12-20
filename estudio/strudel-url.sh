#!/usr/bin/env bash
# strudel-url.sh FICHERO.js: el enlace de Strudel que abre ese código en el REPL. Es «nix run .#strudel-url --
# FICHERO.js». El formato clásico de Strudel: el código en UTF-8, en base64 (sin cortes de línea) y con
# encodeURIComponent (+, / y = escapados), detrás de «#». Hoy Strudel, al compartir, comprime (deflate y base64url,
# con «~» delante), pero sigue leyendo este (hash2code en website/src/hashing.mjs). ESTUDIO_STRUDEL_URL cambia la
# web (https://strudel.cc/).
# No sube nada a ningún sitio: el código va entero en el enlace.
set -euo pipefail
[ $# -eq 1 ] || { echo "uso: nix run .#strudel-url -- FICHERO.js" >&2; exit 2; }
[ -f "$1" ] || { echo "strudel-url: $1 no existe" >&2; exit 2; }
web=${ESTUDIO_STRUDEL_URL:-https://strudel.cc/}
printf '%s#%s\n' "$web" "$(base64 -w0 <"$1" | sed 's/+/%2B/g; s|/|%2F|g; s/=/%3D/g')"

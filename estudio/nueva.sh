#!/usr/bin/env bash
# nueva.sh NOMBRE: una canción nueva, tidal/NOMBRE.tidal, desde la plantilla (estudio/nueva.plantilla). Es
# «nix run .#nueva -- NOMBRE».
#
# La plantilla trae lo que toda canción del estudio necesita y que se olvida: la cabecera con la historia y las
# secciones (las leen el pane del compás, .#tocar --una-vez y .#grabar), setcps, la función seccion (mask por
# compases), los programas de las capas de Surge a su sitio y la rueda de tono al centro (con las capas de
# «instrumentos»: el del proyecto o el de la semilla) y resetCycles al final. Pasa .#check tal cual.
#
# NOMBRE: minúsculas, números y guiones (es el nombre del fichero). No pisa una canción que ya existe.
# ESTUDIO_CANCIONES: la carpeta (tidal por defecto).
set -euo pipefail
: "${ESTUDIO_PLANTILLA:?se lanza con nix run .#nueva}" "${ESTUDIO_INSTRUMENTOS:?se lanza con nix run .#nueva}"
nombre=${1:-}
[ $# -eq 1 ] && [[ $nombre =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || {
  echo "uso: nix run .#nueva -- NOMBRE (minúsculas, números y guiones: es el nombre del fichero)" >&2; exit 2; }
carpeta=${ESTUDIO_CANCIONES:-tidal}
destino="$carpeta/$nombre.tidal"
[ ! -e "$destino" ] || { echo "nueva: $destino ya existe: no la piso" >&2; exit 1; }
instrumentos=instrumentos; [ -f "$instrumentos" ] || instrumentos=$ESTUDIO_INSTRUMENTOS

# Las capas de Surge, en su orden (el de progNum).
mapfile -t capas < <(awk '$1 == "capa" { print $2 }' "$instrumentos")
programas="" bends=""
for i in "${!capas[@]}"; do
  programas+="${programas:+, }s \"${capas[$i]}\" # midicmd \"program\" # progNum $i"
  bends+="${bends:+, }s \"${capas[$i]}\" # midicmd \"bend\" # midibend 8192"
done
# Sin capas de Surge, nada que poner a su sitio («silence» deja el once vacío y válido).
programas=${programas:-silence} bends=${bends:-silence}
# Cada papel de la plantilla, con la capa de ese nombre si la hay; si no, la primera capa; si no hay, superpiano.
papel() {
  local c
  for c in "${capas[@]}"; do [ "$c" = "$1" ] && { echo "$c"; return; }; done
  echo "${capas[0]:-superpiano}"
}

mkdir -p "$carpeta"
awk -v nombre="$nombre" -v fecha="$(date +%F)" -v programas="$programas" -v bends="$bends" \
    -v colchon="$(papel colchon)" -v bajo="$(papel bajo)" -v melodia="$(papel melodia)" '
  function pon(marca, valor) { while ((i = index($0, marca)) > 0) $0 = substr($0, 1, i - 1) valor substr($0, i + length(marca)) }
  { pon("@NOMBRE@", nombre); pon("@FECHA@", fecha); pon("@PROGRAMAS@", programas); pon("@BENDS@", bends)
    pon("@COLCHON@", colchon); pon("@BAJO@", bajo); pon("@MELODIA@", melodia); print }' \
  "$ESTUDIO_PLANTILLA" >"$destino"
echo "nueva: $destino (32 compases a 120 BPM, en 4 secciones; cuenta la historia en la cabecera y cambia lo que quieras)"
echo "nueva: tócala con nix run .#tocar -- $destino (--una-vez, una vez) y compruébala con nix run .#check"

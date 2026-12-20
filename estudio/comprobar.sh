#!/usr/bin/env bash
# comprobar.sh [CANCIÓN.tidal...]: cada canción evalúa en ghci, sin sonar. Son los tests de las canciones.
#
# Por canción: arranca Tidal en silencio (silencio.ghci: sin destinos, no manda nada a SuperDirt), le manda la
# canción sentencia a sentencia (trocear.awk) y al final consulta cada capa en los compases que dice su cabecera
# («-- N compases»; si no, 128), para que salga también un error que Tidal solo ve al tocar.
# Sin argumentos, todas las .tidal del proyecto (las que git conoce).
# Antes, las muestras: cada carpeta de samples/ con su origen y su licencia en samples/README.org (muestras()).
# Sale con 0 si todas evalúan, 1 si alguna no (dice la canción, la línea y el error) o si no hay ninguna, y 2 si
# falta algo del estudio.
set -uo pipefail
for v in ESTUDIO_GHCI ESTUDIO_SILENCIO ESTUDIO_TROCEAR; do
  [ -n "${!v:-}" ] || { echo "check: falta $v (se lanza con nix run .#check)" >&2; exit 2; }
done

# Sin locale (el sandbox de nix flake check), ghci muere callado con la primera tilde de una canción.
export LC_ALL=C.UTF-8

canciones=()
if [ $# -gt 0 ]; then
  canciones=("$@")
elif git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  mapfile -t canciones < <(git ls-files -- '*.tidal')
else
  mapfile -t canciones < <(find . -name '*.tidal' -not -path './.data/*' | sed 's|^\./||' | sort)
fi
[ "${#canciones[@]}" -gt 0 ] || { echo "check: no hay ninguna canción .tidal que comprobar" >&2; exit 1; }

# Fuerza cada capa (con el «all» global aplicado) en N ciclos (los compases de la cabecera, «-- N compases»; si no lo
# dice, 128): show recorre todos los eventos y sus valores. @@N se cambia por el número de cada canción.
fuerza=':{
do { pm <- EstudioM.readMVar (EstudioT.sPMapMV tidalInst)
   ; f <- EstudioM.readMVar (EstudioT.sGlobalFMV tidalInst)
   ; let n = sum [ length (show (queryArc (f (EstudioT.psPattern ps)) (Arc 0 @@N))) | ps <- EstudioMapa.elems pm ]
   ; n `seq` putStrLn ("@@capas " ++ show (EstudioMapa.size pm)) }
:}'

# Las muestras propias (samples/NOMBRE/, una carpeta por «s "NOMBRE"»): cada carpeta con audio tiene su fila en
# samples/README.org (| NOMBRE | origen | autor | licencia |), con el origen y la licencia escritos, y cada fila es de
# una carpeta que está (el audio de las muestras va en git: un clon sin él no suena igual). Sin samples/, nada.
muestras() {
  local fichas=samples/README.org mal=0 carpeta fila filas
  [ -d samples ] || return 0
  if [ ! -f "$fichas" ]; then
    echo "check: samples/ no tiene README.org (una fila por carpeta: | carpeta | origen | autor | licencia |)"
    return 1
  fi
  # Las filas de datos: las de la tabla que no son la cabecera (la primera) ni las rayas.
  filas=$(awk -F'|' '/^[ \t]*\|/ && !/^[ \t]*\|-/ { n++; if (n == 1) next
      for (i = 2; i <= 5; i++) { gsub(/^[ \t]+|[ \t]+$/, "", $i) } print $2 "\t" $3 "\t" $5 }' "$fichas")
  while IFS= read -r carpeta; do
    fila=$(awk -F'\t' -v c="$carpeta" '$1 == c' <<< "$filas")
    if [ -z "$fila" ]; then
      echo "check: samples/$carpeta no está en samples/README.org (su origen y su licencia)"; mal=1
    elif [ -z "$(cut -f2 <<< "$fila")" ] || [ -z "$(cut -f3 <<< "$fila")" ]; then
      echo "check: samples/$carpeta: en samples/README.org le falta el origen o la licencia"; mal=1
    fi
  done < <(find samples -mindepth 2 -maxdepth 2 -type f \( -iname '*.wav' -o -iname '*.flac' -o -iname '*.aif*' \
      -o -iname '*.ogg' -o -iname '*.mp3' \) | cut -d/ -f2 | sort -u)
  while IFS=$'\t' read -r carpeta _; do
    [ -z "$carpeta" ] || [ -d "samples/$carpeta" ] ||
      { echo "check: samples/README.org habla de «$carpeta», que no está en samples/ (¿falta su audio en git?)"; mal=1; }
  done <<< "$filas"
  [ "$mal" -eq 1 ] || echo "check: samples/: cada carpeta tiene su origen y su licencia en samples/README.org"
  return "$mal"
}

rc=0
muestras || rc=1
for c in "${canciones[@]}"; do
  if [ ! -f "$c" ]; then echo "check: $c: no existe"; rc=1; continue; fi
  compases=$(awk -f "$ESTUDIO_CABECERA" "$c" | awk '$1 == "total" { print $2 }')
  case $compases in ''|*[!0-9]*|0) compases=128 ;; esac
  salida=$({
    cat "$ESTUDIO_SILENCIO"
    awk -v marcas=1 -f "$ESTUDIO_TROCEAR" "$c"
    echo 'putStrLn "@@linea fin"'
    printf '%s\n' "${fuerza//@@N/$compases}"
  } | "$ESTUDIO_GHCI" -v0 -ignore-dot-ghci 2>&1)
  # El informe: la línea de la última marca antes de cada error, y el error con sus líneas de debajo.
  awk -v c="$c" -v compases="$compases" '
    /^@@linea / { linea = $2; next }
    /^@@capas / { capas = $2; fin = 1; next }
    /: error/ || /^\*\*\* Exception/ || /^<interactive>.*[Ee]rror/ {
      donde = (linea == "fin") ? c ": al tocar las capas" : c ":" linea ":"
      print "check: " donde " " $0; quedan = 6; mal = 1; next
    }
    quedan > 0 && !/^@@/ { print "    " $0; quedan--; next }
    !/^@@/ { ultimas[++n % 8] = $0 }
    END {
      if (mal) exit 1
      if (!fin) {
        print "check: " c ": ghci no ha llegado al final de la canción; lo último que ha dicho:"
        for (i = n - 7; i <= n; i++) if (i > 0) print "    " ultimas[i % 8]
        exit 1
      }
      print "check: " c ": evalúa (" capas (capas == 1 ? " capa" : " capas") ", " compases " compases)"
    }' <<< "$salida" || rc=1
done
exit "$rc"

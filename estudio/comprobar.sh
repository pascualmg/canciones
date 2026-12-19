#!/usr/bin/env bash
# comprobar.sh [CANCIÓN.tidal...]: cada canción evalúa en ghci, sin sonar. Son los tests de las canciones.
#
# Por canción: arranca Tidal en silencio (silencio.ghci: sin destinos, no manda nada a SuperDirt), le manda la
# canción sentencia a sentencia (trocear.awk) y al final consulta 128 ciclos de cada capa, para que salga también un
# error que Tidal solo ve al tocar. Sin argumentos, todas las .tidal del proyecto (las que git conoce).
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

# Fuerza cada capa (con el «all» global aplicado) en 128 ciclos: show recorre todos los eventos y sus valores.
fuerza=':{
do { pm <- EstudioM.readMVar (EstudioT.sPMapMV tidalInst)
   ; f <- EstudioM.readMVar (EstudioT.sGlobalFMV tidalInst)
   ; let n = sum [ length (show (queryArc (f (EstudioT.psPattern ps)) (Arc 0 128))) | ps <- EstudioMapa.elems pm ]
   ; n `seq` putStrLn ("@@capas " ++ show (EstudioMapa.size pm)) }
:}'

rc=0
for c in "${canciones[@]}"; do
  if [ ! -f "$c" ]; then echo "check: $c: no existe"; rc=1; continue; fi
  salida=$({
    cat "$ESTUDIO_SILENCIO"
    awk -v marcas=1 -f "$ESTUDIO_TROCEAR" "$c"
    echo 'putStrLn "@@linea fin"'
    printf '%s\n' "$fuerza"
  } | "$ESTUDIO_GHCI" -v0 -ignore-dot-ghci 2>&1)
  # El informe: la línea de la última marca antes de cada error, y el error con sus líneas de debajo.
  awk -v c="$c" '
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
      print "check: " c ": evalúa (" capas (capas == 1 ? " capa)" : " capas)")
    }' <<< "$salida" || rc=1
done
exit "$rc"

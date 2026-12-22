#!/usr/bin/env bash
# Baja instrumentos afinados de VSCO 2 Community Edition (Versilian Studios, CC0) y los deja «tocables por nota»: cada
# carpeta samples/pn-*/ tiene 128 ficheros, 000.wav … 127.wav, uno por nota MIDI. Así `n 60` es el Do central de verdad
# (y no «el fichero número 60», que es lo que hace SuperDirt con una carpeta). Las notas que no están grabadas salen de
# la más cercana, subida o bajada de tono (como mucho un par de semitonos en el rango del instrumento).
#   pn-piano (piano vertical, dinámica media) · pn-suave (el mismo, pianissimo) · pn-arpa · pn-glock · pn-marimba
#   pn-campanas (campanas nepalíes: sin afinar, por índice)
# Uso: herramientas/bajar-piano.sh   (y reiniciar superdirt para que las cargue)
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)/samples"
B=https://raw.githubusercontent.com/sgossner/VSCO-2-CE/master
arbol=$(curl -s "https://api.github.com/repos/sgossner/VSCO-2-CE/git/trees/master?recursive=1")
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
midi() { local l=${1:0:1} a=0 o=${1: -1} b; [ "${1:1:1}" = "#" ] && a=1
  case $l in C) b=0;; D) b=2;; E) b=4;; F) b=5;; G) b=7;; A) b=9;; B) b=11;; esac; echo $(( (o+1)*12 + b + a )); }
baja() { curl -sfL "$B/$(sed 's/ /%20/g; s/#/%23/g' <<<"$1")" -o "$2"; }
lista() { jq -r --arg p "$1/" '.tree[]|select(.type=="blob")|.path|select(startswith($p))' <<<"$arbol" | grep -E "$2"; }

# rellena DESTINO DURACION: de $t/src/NNN.wav (NNN = nota MIDI grabada) a DESTINO/000..127.wav, cada uno desde la
# grabada más cercana, cambiando la velocidad (tono) lo justo. DURACION en segundos, con fundido al final.
rellena() {
  local dst=$1 dur=$2 notas n m d mejor sr
  notas=$(ls "$t/src" | sed 's/\.wav//' | sort -n)
  rm -rf "$dst"; mkdir -p "$dst"
  for n in $(seq 0 127); do
    mejor=""; for m in $notas; do m=$((10#$m)); d=$(( n > m ? n - m : m - n ))
      if [ -z "$mejor" ] || [ "$d" -lt "${mejor#* }" ]; then mejor="$m $d"; fi; done
    m=${mejor% *}
    sr=$(awk "BEGIN{printf \"%d\", 44100 * 2 ^ (($n - $m) / 12)}")
    ffmpeg -nostdin -loglevel error -y -i "$t/src/$(printf '%03d' "$m").wav" -ac 2 \
      -af "aresample=44100,asetrate=$sr,aresample=44100,atrim=0:$dur,afade=t=out:st=$(awk "BEGIN{print $dur - 0.6}"):d=0.6" \
      "$dst/$(printf '%03d' "$n").wav"
  done
  echo "$dst: 128 notas (grabadas: $(wc -w <<<"$notas"))"
}

# Piano vertical (Simon Dalzell / Ivy Audio): Player_dynD_rr1_KKK.wav; KKK = 0, 2, 4… es la tecla 21 + 2·KKK.
piano() { rm -rf "$t/src"; mkdir -p "$t/src"
  lista "Keys/Upright Piano" "Player_$1_rr1_[0-9]+\.wav" | while read -r p; do
    k=$(basename "$p" .wav | grep -oE '[0-9]+$'); baja "$p" "$t/src/$(printf '%03d' $((21 + 2 * 10#$k))).wav"; done; }
piano dyn2; rellena pn-piano 7
piano dyn1; rellena pn-suave 7

# Por nombre de nota en el fichero (_A4_, _C5.wav…).
por_nota() { rm -rf "$t/src"; mkdir -p "$t/src"
  lista "$1" "$2" | while read -r p; do n=$(basename "$p" | grep -oE '_[A-G]#?[0-9](_|\.)' | head -1 | tr -d '_.') || continue
    baja "$p" "$t/src/$(printf '%03d' "$(midi "$n")").wav"; done; }
por_nota "Strings/Harp" '_mf\.wav$'; rellena pn-arpa 5
por_nota "Percussion/Glock" 'glock_medium_'; rellena pn-glock 4
por_nota "Percussion/Marimba" '_loud_01\.wav$'; rellena pn-marimba 2.5

# Campanas: tal cual, por índice.
rm -rf pn-campanas; mkdir -p pn-campanas; i=0
lista "Miscellania Raw/Misc 2/NepaleseBells" '\.wav$' | while read -r p; do baja "$p" "$t/c.wav"
  ffmpeg -nostdin -loglevel error -y -i "$t/c.wav" -ar 44100 "pn-campanas/$(printf '%02d' $i).wav"; i=$((i + 1)); done
echo "pn-campanas: $(ls pn-campanas | wc -l)"
echo "Reinicia superdirt para que las cargue."

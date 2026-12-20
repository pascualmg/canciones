#!/usr/bin/env bash
# mesa.sh: el crossfader del directo. Dos platos (A y B) que toca el compositor en Tidal; el humano solo mezcla.
# Izquierda/derecha mueven el fader (A <-> B), 1-9 saltan a una posición, a = todo A, b = todo B, q = salir.
# Manda a Tidal (sus mandos externos: 127.0.0.1:6010 el plato a y :6110 el plato b) dos valores con curva de igual potencia: «a» y «b».
# En Tidal, cada plato se multiplica por el suyo:  p "platoA" $ ... |* gain (cF 1 "a")
# Se lanza en la máquina del estudio (o por ssh desde otro portátil: el teclado viaja por ssh).
set -u
OSCSEND=${OSCSEND:-$(command -v oscsend || echo "nix shell nixpkgs#liblo -c oscsend")}
pos=0   # 0 = todo A, 20 = todo B
manda() {
  read -r a b < <(awk -v p="$pos" 'BEGIN{x=p/20; printf "%.3f %.3f", cos(x*1.5708), sin(x*1.5708)}')
  # a los dos platos: el a escucha en 6010 y el b (ESTUDIO_PLATO=b) en 6110; cada uno usa el suyo
  for puerto in 6010 6110; do
    $OSCSEND 127.0.0.1 $puerto /ctrl sf a "$a" >/dev/null 2>&1
    $OSCSEND 127.0.0.1 $puerto /ctrl sf b "$b" >/dev/null 2>&1
  done
  barra=""; for i in $(seq 0 20); do if [ "$i" -eq "$pos" ]; then barra+="█"; else barra+="─"; fi; done
  printf '\033[H\033[2J\n   LA MESA   (← →  mueven · a / b · 1-9 · q sale)\n\n   A  %s  B\n\n   A %3.0f%%    B %3.0f%%\n' \
    "$barra" "$(awk -v v="$a" 'BEGIN{print v*100}')" "$(awk -v v="$b" 'BEGIN{print v*100}')"
}
manda
while IFS= read -rsn1 k; do
  if [ "$k" = $'\e' ]; then read -rsn2 k2; k+=$k2; fi
  case "$k" in
    $'\e[D') [ "$pos" -gt 0 ] && pos=$((pos - 1)) ;;
    $'\e[C') [ "$pos" -lt 20 ] && pos=$((pos + 1)) ;;
    a) pos=0 ;; b) pos=20 ;;
    [1-9]) pos=$(( (k - 1) * 20 / 8 )) ;;
    q) break ;;
  esac
  manda
done

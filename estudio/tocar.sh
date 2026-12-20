#!/usr/bin/env bash
# tocar.sh CANCIÓN.tidal [--desde N] [--una-vez] | --parar: manda una canción entera al Tidal del panel de
# «nix run .#dev», sentencia a sentencia (trocear.awk), escribiendo en .data/tidal.in, que ese Tidal lee. No toca el
# teclado de nadie: lo usan un agente o una terminal mientras el humano mira el panel. --parar manda «hush».
#
#   --desde N    empieza en el compás N (setCycle N tras la canción): para retocar el compás 70 sin esperar al 69
#   --una-vez    la toca una vez: espera al final del último compás (el de la cabecera: «-- N compases» o el final de
#                la última sección) y manda «hush». Sin --desde, empieza en el 0 (resetCycles). Ctrl+C la para.
set -euo pipefail
: "${ESTUDIO_TROCEAR:?se lanza con nix run .#tocar}"
raiz=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
entrada="${ESTUDIO_TIDAL_IN:-${ESTUDIO_DATA:-$raiz/.data}/tidal.in}"
uso() { echo "uso: nix run .#tocar -- CANCIÓN.tidal [--desde N] [--una-vez] | --parar" >&2; exit 2; }
cancion="" desde="" una_vez="" parar=""
while [ $# -gt 0 ]; do
  case "$1" in
    --parar) parar=si ;;
    --una-vez) una_vez=si ;;
    --desde) shift; desde=${1:-}; [[ $desde =~ ^[0-9]+$ ]] || { echo "tocar: --desde es un compás (un número)" >&2; exit 2; } ;;
    -*) uso ;;
    *) [ -z "$cancion" ] || uso; cancion=$1 ;;
  esac
  shift
done
if [ -n "$parar" ]; then [ -z "$cancion$desde$una_vez" ] || uso; else [ -n "$cancion" ] || uso; fi
[ -e "$entrada" ] || { echo "tocar: no hay $entrada: levanta antes el estudio con nix run .#dev" >&2; exit 3; }
if [ -n "$parar" ]; then
  echo hush >>"$entrada"
  exit 0
fi
[ -f "$cancion" ] || { echo "tocar: $cancion no existe" >&2; exit 2; }
total=""
if [ -n "$una_vez" ]; then
  : "${ESTUDIO_COMPAS_BIN:?se lanza con nix run .#tocar}" "${ESTUDIO_CABECERA:?se lanza con nix run .#tocar}"
  total=$(awk -f "$ESTUDIO_CABECERA" "$cancion" | awk '$1 == "total" { print $2 }')
  if [ -z "$total" ] || [ "$total" -le 0 ]; then
    echo "tocar: --una-vez: la cabecera de $cancion no dice cuántos compases tiene («-- N compases» o las secciones «-- A-B NOMBRE»)" >&2
    exit 2
  fi
  if [ "${desde:-0}" -ge "$total" ]; then echo "tocar: --desde $desde: la canción tiene $total compases (del 0 al $((total - 1)))" >&2; exit 2; fi
fi
# La canción que suena, para el pane del compás (nix run .#ide).
realpath "$cancion" >"$(dirname "$entrada")/cancion"
awk -f "$ESTUDIO_TROCEAR" "$cancion" >>"$entrada"
if [ -n "$desde" ]; then
  echo "setCycle $desde" >>"$entrada"
elif [ -n "$una_vez" ]; then
  echo resetCycles >>"$entrada"
fi
[ -n "$una_vez" ] || exit 0

trap 'echo hush >>"$entrada"; echo "tocar: cortada" >&2; exit 130' INT TERM
echo "tocar: $(basename "$cancion"), del compás ${desde:-0} al $((total - 1)), una vez" >&2
if ! "$ESTUDIO_COMPAS_BIN" hasta "$total" "${desde:-0}"; then
  echo hush >>"$entrada"
  echo "tocar: no suena nada (ni un compás en ${ESTUDIO_COMPAS_ESPERA:-30} s): ¿está levantado nix run .#dev?" >&2
  exit 1
fi
echo hush >>"$entrada"
echo "tocar: compás $total: hush" >&2

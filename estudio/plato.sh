# shellcheck shell=bash
# plato.sh (se carga con «source», no se ejecuta): el plato del estudio, para tener dos estudios a la vez en la misma
# máquina (el plato A y el plato B, como en una mesa de DJ) sin que se pisen: ni los puertos, ni la carpeta de datos,
# ni los nombres de JACK.
#
#   ESTUDIO_PLATO   a (por defecto), b, c… una letra. El plato a es el estudio de siempre: los puertos de siempre,
#                   .data/ y los nombres de siempre (SuperCollider, gm, limitador…). El plato b suma 100 a cada puerto,
#                   guarda en .data/plato-b/ y pone «-b» detrás de cada nombre de JACK (SuperCollider-b, gm-b,
#                   limitador-b…); el c, 200 y «-c»; y así.
#
# Lo que deja exportado (cada uno se puede fijar a mano; si no, sale del plato):
#   ESTUDIO_DATA             la carpeta de datos (.data o .data/plato-X)
#   ESTUDIO_PUERTO           el de SuperDirt, al que manda Tidal (57120)
#   ESTUDIO_PUERTO_SCSYNTH   el de scsynth (57110)
#   ESTUDIO_PUERTO_TIDAL     el de los controles de Tidal (6010)
#   ESTUDIO_PUERTO_RACK      el OSC de Carla, el de nix run .#rack (22752)
#   ESTUDIO_PUERTO_RED       el primero de los tres UDP de .#enviar y .#recibir (ROC: audio, reparación y control; 10001)
# Y, siempre del plato (no se fijan a mano): ESTUDIO_SUFIJO («» o «-X») y ESTUDIO_SC_JACK, el nombre del cliente
# JACK de SuperDirt (SuperCollider o SuperCollider-X).
#
# Un valor heredado que es el de otro plato (ESTUDIO_PLATO_DE: el plato que lo exportó; p. ej., el plato b lanzado
# desde un pane del plato a) no cuenta como fijado a mano: se recalcula para este plato.
ESTUDIO_PLATO=${ESTUDIO_PLATO:-a}
case "$ESTUDIO_PLATO" in
  [a-z]) ;;
  *) echo "estudio: ESTUDIO_PLATO=$ESTUDIO_PLATO no es un plato (una letra: a, b, c…)" >&2; exit 2 ;;
esac
_plato_n() { printf '%d' "$(( $(printf '%d' "'$1") - 97 ))"; }
_plato_k=$(_plato_n "$ESTUDIO_PLATO")
_plato_de=$(_plato_n "${ESTUDIO_PLATO_DE:-$ESTUDIO_PLATO}")
_plato_raiz=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
_plato_datos() { if [ "$1" = a ]; then echo "$_plato_raiz/.data"; else echo "$_plato_raiz/.data/plato-$1"; fi; }
_plato_pon() {
  local v=$1 base=$2 actual=${!1:-}
  if [ -z "$actual" ] || [ "$actual" = "$(( base + 100 * _plato_de ))" ]; then export "$v=$(( base + 100 * _plato_k ))"; fi
}
_plato_pon ESTUDIO_PUERTO 57120
_plato_pon ESTUDIO_PUERTO_SCSYNTH 57110
_plato_pon ESTUDIO_PUERTO_TIDAL 6010
_plato_pon ESTUDIO_PUERTO_RACK 22752
_plato_pon ESTUDIO_PUERTO_RED 10001
if [ -z "${ESTUDIO_DATA:-}" ] || [ "$ESTUDIO_DATA" = "$(_plato_datos "${ESTUDIO_PLATO_DE:-$ESTUDIO_PLATO}")" ]; then
  ESTUDIO_DATA=$(_plato_datos "$ESTUDIO_PLATO")
fi
if [ "$_plato_k" -eq 0 ]; then ESTUDIO_SUFIJO=""; else ESTUDIO_SUFIJO="-$ESTUDIO_PLATO"; fi
ESTUDIO_SC_JACK="SuperCollider$ESTUDIO_SUFIJO"
export ESTUDIO_PLATO ESTUDIO_PLATO_DE=$ESTUDIO_PLATO ESTUDIO_DATA ESTUDIO_SUFIJO ESTUDIO_SC_JACK
unset -f _plato_n _plato_datos _plato_pon
unset _plato_k _plato_de _plato_raiz

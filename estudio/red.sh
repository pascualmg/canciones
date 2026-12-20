#!/usr/bin/env bash
# red.sh enviar|recibir IP: el audio del estudio de un portátil a otro, por la red privada (la de casa o una VPN), con
# ROC (el módulo de PipeWire: audio por UDP con corrección de errores). Son «nix run .#enviar -- IP» y
# «nix run .#recibir -- IP».
#
#   enviar IP    manda la salida del estudio (los dos puertos del limitador del plato, nunca el micro) al portátil de esa
#                IP, hasta Ctrl+C. Mientras manda, desenchufa de su entrada cualquier otra cosa que le enchufen.
#   recibir IP   escucha en esa IP (una de este portátil) lo que mande el otro, hasta Ctrl+C. Sale como el nodo
#                estudio-recibir (con el sufijo del plato: estudio-recibir-b) y el gestor de sesión lo lleva a los
#                altavoces; con --sin-conectar, no (para enchufarlo a mano o a .#mesa).
#
# Solo redes privadas: 10/8, 172.16/12, 192.168/16, 100.64/10 (la de las VPN de malla) y 127/8. Otra IP, nada. Los
# puertos, UDP: ESTUDIO_PUERTO_RED y los dos siguientes (10001-10003 en el plato a; estudio/plato.sh); el que recibe
# tiene que tenerlos abiertos en su cortafuegos para esa red. ESTUDIO_RED_LATENCIA, la latencia del que recibe, en ms
# (200 por defecto: con wifi, menos se entrecorta). ESTUDIO_ENVIAR_PUERTOS (dos puertos separados por coma) manda otros.
set -uo pipefail
exec </dev/null
orden=${1:-} ip=${2:-} opcion=${3:-}
uso() { echo "uso: nix run .#enviar -- IP | nix run .#recibir -- IP [--sin-conectar]" >&2; exit 2; }
case "$orden" in enviar|recibir) ;; *) uso ;; esac
[ -n "$ip" ] || uso
: "${ESTUDIO_PIPEWIRE:?se lanza con nix run .#$orden}"

# Una IPv4 de una red privada (y bien escrita).
privada() {
  local a b c d
  IFS=. read -r a b c d <<< "$1"
  for o in "$a" "$b" "$c" "$d"; do [[ "$o" =~ ^[0-9]{1,3}$ ]] && [ "$o" -le 255 ] || return 1; done
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
  [ "$a" -eq 10 ] || [ "$a" -eq 127 ] || { [ "$a" -eq 172 ] && [ "$b" -ge 16 ] && [ "$b" -le 31 ]; } ||
    { [ "$a" -eq 192 ] && [ "$b" -eq 168 ]; } || { [ "$a" -eq 100 ] && [ "$b" -ge 64 ] && [ "$b" -le 127 ]; }
}
if ! privada "$ip"; then
  echo "$orden: $ip no es una IP de una red privada (10/8, 172.16/12, 192.168/16, 100.64/10 o 127/8): no mando ni escucho fuera" >&2
  exit 2
fi

sufijo=${ESTUDIO_SUFIJO:-}
puerto=${ESTUDIO_PUERTO_RED:-10001}
datos="${ESTUDIO_DATA:-$PWD/.data}/red"
mkdir -p "$datos"
nodo="estudio-$orden$sufijo"
if [ "$orden" = enviar ]; then entrada=("$nodo:send_FL" "$nodo:send_FR"); else entrada=("$nodo:receive_FL" "$nodo:receive_FR"); fi
if pw-link -o -i 2>/dev/null | grep -qxF "${entrada[0]}"; then
  echo "$orden: ya hay un $nodo (¿otro .#$orden abierto?)" >&2
  exit 1
fi

if [ "$orden" = enviar ]; then
  if [ -n "${ESTUDIO_ENVIAR_PUERTOS:-}" ]; then
    lim=("${ESTUDIO_ENVIAR_PUERTOS%%,*}" "${ESTUDIO_ENVIAR_PUERTOS##*,}")
  else
    lim=("limitador$sufijo:Output L" "limitador$sufijo:Output R")
  fi
  salidas=$(pw-link -o 2>/dev/null)
  if ! grep -qxF "${lim[0]}" <<< "$salidas" || ! grep -qxF "${lim[1]}" <<< "$salidas"; then
    echo "enviar: no está el limitador del estudio (${lim[0]}, ${lim[1]}): levanta el estudio (nix run .#ide o .#dev)" >&2
    exit 1
  fi
  modulo="libpipewire-module-roc-sink"
  args="remote.ip = $ip remote.source.port = $puerto remote.repair.port = $((puerto + 1)) remote.control.port = $((puerto + 2))
    sink.props = { media.class = \"Stream/Input/Audio\" node.autoconnect = false node.dont-reconnect = true
                   audio.position = [ FL FR ] node.name = \"$nodo\" node.description = \"estudio: enviar a $ip\" }"
else
  if ! ip -o -4 addr show 2>/dev/null | awk '{ sub(/\/.*/, "", $4); print $4 }' | grep -qxF "$ip"; then
    echo "recibir: $ip no es de este portátil: di una de sus IP (ip -4 addr), la de la red por la que llega" >&2
    exit 2
  fi
  conectar=true; [ "$opcion" = --sin-conectar ] && conectar=false
  modulo="libpipewire-module-roc-source"
  args="local.ip = $ip local.source.port = $puerto local.repair.port = $((puerto + 1)) local.control.port = $((puerto + 2))
    sess.latency.msec = ${ESTUDIO_RED_LATENCIA:-200}
    source.props = { media.class = \"Stream/Output/Audio\" node.autoconnect = $conectar
                     audio.position = [ FL FR ] node.name = \"$nodo\" node.description = \"estudio: recibir en $ip\" }"
fi
# Un cliente de PipeWire solo con el módulo de ROC (el PipeWire del sistema no se toca: al salir, el nodo se va).
cat > "$datos/$orden.conf" <<EOF
context.properties = { log.level = 2 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert  support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-adapter }
  { name = $modulo args = { fec.code = rs8m $args } }
]
EOF

pid=""
# shellcheck disable=SC2329  # la lanza el trap de EXIT
para() {
  trap - EXIT INT TERM
  [ -z "$pid" ] || kill "$pid" 2>/dev/null
  wait 2>/dev/null
}
trap para EXIT
trap 'exit 130' INT TERM
"$ESTUDIO_PIPEWIRE" -c "$datos/$orden.conf" > "$datos/$orden.log" 2>&1 &
pid=$!
for _ in $(seq 50); do
  pw-link -o -i 2>/dev/null | grep -qxF "${entrada[1]}" && break
  kill -0 "$pid" 2>/dev/null || break
  sleep 0.1
done
if ! pw-link -o -i 2>/dev/null | grep -qxF "${entrada[1]}"; then
  echo "$orden: el módulo de ROC no arranca:" >&2
  tail -n 5 "$datos/$orden.log" >&2
  exit 1
fi

if [ "$orden" = recibir ]; then
  echo "recibir: escucho en $ip, UDP $puerto-$((puerto + 2)) (ROC, latencia ${ESTUDIO_RED_LATENCIA:-200} ms); llega por ${entrada[0]} y ${entrada[1]}$([ "$conectar" = true ] && echo ", a los altavoces")"
  echo "recibir: si no llega nada, abre esos puertos UDP en el cortafuegos de este portátil para esa red"
  wait "$pid"
  exit 0
fi

if ! pw-link "${lim[0]}" "${entrada[0]}" || ! pw-link "${lim[1]}" "${entrada[1]}"; then
  echo "enviar: no puedo enchufar el limitador" >&2
  exit 1
fi
echo "enviar: mando «${lim[0]}» y «${lim[1]}» a $ip, UDP $puerto-$((puerto + 2)) (ROC); Ctrl+C para"
# Lo que entra en el envío: solo el limitador. Si alguien (el gestor de sesión, otra app) le enchufa otra cosa, fuera.
while kill -0 "$pid" 2>/dev/null; do
  pw-link -l 2>/dev/null | awk -v a="${entrada[0]}" -v b="${entrada[1]}" '
    /^[^ \t]/ { p = $0; next }
    (p == a || p == b) && /\|<-/ { s = $0; sub(/^.*\|<- */, "", s); print p "\t" s }' |
    while IFS=$'\t' read -r destino origen; do
      [ "$origen" = "${lim[0]}" ] && [ "$destino" = "${entrada[0]}" ] && continue
      [ "$origen" = "${lim[1]}" ] && [ "$destino" = "${entrada[1]}" ] && continue
      pw-link -d "$origen" "$destino" 2>/dev/null && echo "enviar: desenchufo $origen -> $destino (solo se manda el limitador)"
    done
  sleep 0.5
done
echo "enviar: el módulo de ROC se ha parado:" >&2
tail -n 5 "$datos/enviar.log" >&2
exit 1

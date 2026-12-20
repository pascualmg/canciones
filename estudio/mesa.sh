#!/usr/bin/env bash
# mesa.sh: la mesa de mezclas de los dos platos, con un crossfader. Es «nix run .#mesa».
#
#   plato A   el de aquí: los dos puertos del limitador del plato (limitador:Output L y R)
#   plato B   el que llega por la red: los de .#recibir (estudio-recibir:receive_FL y FR)
#
# Cada plato entra en un nodo de la mesa (mesa-a, mesa-b: dos pw-loopback) que sale a los altavoces; la mesa les pone
# el volumen con una curva de igual potencia (A = cos, B = sen: en el centro, los dos a 0.71 y la suma suena igual).
# Mientras está abierta, lo que iba de los platos directo a los altavoces pasa por ella; al salir, vuelve como estaba.
# Lo que va a otro sitio (una grabación, el directo, .#enviar) no se toca.
#
# Teclas: ← → mueven el fader, a = todo A, b = todo B, 1-9 saltan (1 = A, 5 = el centro, 9 = B), q sale.
# Con --midi [PUERTO]: también un mando MIDI (un CC, ESTUDIO_MESA_CC, 1 por defecto: la rueda de modulación) mueve el
# fader; PUERTO es el puerto ALSA del controlador (aconnect -l); sin él, la mesa abre el suyo para enchufárselo.
#
# ESTUDIO_MESA_A y ESTUDIO_MESA_B (dos puertos separados por coma) cambian los platos; ESTUDIO_MESA_SALIDA (dos
# puertos), la salida (por defecto, la que diga el gestor de sesión: los altavoces).
set -uo pipefail
midi=no puerto_midi=""
while [ $# -gt 0 ]; do
  case "$1" in
    --midi) midi=si; if [ -n "${2:-}" ] && [ "${2#-}" = "$2" ]; then puerto_midi=$2; shift; fi ;;
    -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "uso: nix run .#mesa [-- --midi [PUERTO]]" >&2; exit 2 ;;
  esac
  shift
done
sufijo=${ESTUDIO_SUFIJO:-}
datos="${ESTUDIO_DATA:-$PWD/.data}/mesa"
mkdir -p "$datos"
dos() { printf '%s\n%s\n' "${1%%,*}" "${1##*,}"; }
mapfile -t a < <(dos "${ESTUDIO_MESA_A:-limitador$sufijo:Output L,limitador$sufijo:Output R}")
mapfile -t b < <(dos "${ESTUDIO_MESA_B:-estudio-recibir$sufijo:receive_FL,estudio-recibir$sufijo:receive_FR}")
salidas=$(pw-link -o </dev/null 2>/dev/null)
for p in "${a[@]}" "${b[@]}"; do
  grep -qxF "$p" <<< "$salidas" || echo "mesa: aún no está $p (se enchufa en cuanto aparezca)" >&2
done
if pw-link -i </dev/null 2>/dev/null | grep -q "^mesa-a$sufijo:"; then
  echo "mesa: ya hay una mesa abierta (mesa-a$sufijo)" >&2
  exit 1
fi

pids=() quitados=()
para() {
  trap - EXIT INT TERM
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
  wait 2>/dev/null
  # Lo que iba directo a los altavoces, otra vez como estaba.
  for l in "${quitados[@]}"; do pw-link "${l%%$'\t'*}" "${l#*$'\t'}" </dev/null >/dev/null 2>&1; done
  [ -t 0 ] && printf '\n'
}
trap para EXIT
trap 'exit 130' INT TERM

# Los dos nodos de la mesa.
for x in a b; do
  if [ -n "${ESTUDIO_MESA_SALIDA:-}" ]; then con=false; else con=true; fi
  pw-loopback -n "mesa-$x$sufijo" \
    --capture-props="{ node.name = \"mesa-$x$sufijo\" node.description = \"mesa: plato ${x^^}\" media.class = \"Stream/Input/Audio\" node.autoconnect = false audio.position = [ FL FR ] }" \
    --playback-props="{ node.name = \"mesa-$x$sufijo-salida\" node.description = \"mesa: plato ${x^^}, a la salida\" node.autoconnect = $con audio.position = [ FL FR ] }" \
    </dev/null >"$datos/mesa-$x.log" 2>&1 &
  pids+=($!)
done
for _ in $(seq 50); do
  [ "$(pw-link -o </dev/null 2>/dev/null | grep -cE "^mesa-[ab]$sufijo-salida:output_F[LR]$")" -eq 4 ] && break
  sleep 0.1
done
if [ "$(pw-link -o </dev/null 2>/dev/null | grep -cE "^mesa-[ab]$sufijo-salida:output_F[LR]$")" -ne 4 ]; then
  echo "mesa: los nodos de la mesa no arrancan:" >&2; tail -n 3 "$datos"/mesa-*.log >&2; exit 1
fi
if [ -n "${ESTUDIO_MESA_SALIDA:-}" ]; then
  mapfile -t s < <(dos "$ESTUDIO_MESA_SALIDA")
  for x in a b; do
    pw-link "mesa-$x$sufijo-salida:output_FL" "${s[0]}" </dev/null >/dev/null 2>&1
    pw-link "mesa-$x$sufijo-salida:output_FR" "${s[1]}" </dev/null >/dev/null 2>&1
  done
fi

# Los enchufes de los platos: a la mesa, y lo que iba de ellos directo a un altavoz (un nodo Audio/Sink), fuera.
directos() {
  pw-dump </dev/null 2>/dev/null | jq -r --arg l "$1" --arg r "$2" '
    (map(select(.type == "PipeWire:Interface:Node")) | map({ (.id | tostring): (.info.props."media.class" // "") }) | add) as $clase
    | (map(select(.type == "PipeWire:Interface:Node")) | map({ (.id | tostring): (.info.props."node.name" // "") }) | add) as $nodo
    | (map(select(.type == "PipeWire:Interface:Port")) | map({ (.id | tostring): .info.props }) | add) as $puerto
    | .[] | select(.type == "PipeWire:Interface:Link") | .info
    | ($puerto[.["output-port-id"] | tostring]) as $o | ($puerto[.["input-port-id"] | tostring]) as $i
    | select($o != null and $i != null)
    | ($nodo[$o."node.id" | tostring] + ":" + $o."port.name") as $desde
    | select($desde == $l or $desde == $r)
    | select($clase[$i."node.id" | tostring] == "Audio/Sink")
    | $desde + "\t" + $nodo[$i."node.id" | tostring] + ":" + $i."port.name"'
}
enchufa() {
  local x=$1 l=$2 r=$3
  pw-link "$l" "mesa-$x$sufijo:input_FL" </dev/null >/dev/null 2>&1
  pw-link "$r" "mesa-$x$sufijo:input_FR" </dev/null >/dev/null 2>&1
  while IFS=$'\t' read -r desde hasta; do
    [ -n "$desde" ] || continue
    pw-link -d "$desde" "$hasta" </dev/null >/dev/null 2>&1 && quitados+=("$desde"$'\t'"$hasta")
  done < <(directos "$l" "$r")
}

# El volumen de un nodo de la mesa (lineal, en los dos canales).
volumen() {
  local id
  id=$(pw-dump </dev/null 2>/dev/null | jq -r --arg n "$1" '.[] | select(.type == "PipeWire:Interface:Node" and .info.props."node.name" == $n) | .id' | head -1)
  [ -n "$id" ] && pw-cli s "$id" Props "{ channelVolumes: [ $2, $2 ] }" </dev/null >/dev/null 2>&1
}

pos=0   # 0 = todo A, 20 = todo B
manda() {
  local va vb barra="" i
  read -r va vb < <(awk -v p="$pos" 'BEGIN { x = p / 20; printf "%.3f %.3f", cos(x * 1.5707963), sin(x * 1.5707963) }')
  volumen "mesa-a$sufijo-salida" "$va"
  volumen "mesa-b$sufijo-salida" "$vb"
  if [ -t 1 ]; then
    for i in $(seq 0 20); do if [ "$i" -eq "$pos" ]; then barra+="█"; else barra+="─"; fi; done
    printf '\033[H\033[2J\n   LA MESA   (← → mueven · a / b · 1-9 · q sale%s)\n\n   A  %s  B\n\n   A %3.0f%%    B %3.0f%%\n' \
      "$([ "$midi" = si ] && echo " · MIDI: CC ${ESTUDIO_MESA_CC:-1}")" "$barra" \
      "$(awk -v v="$va" 'BEGIN { print v * 100 }')" "$(awk -v v="$vb" 'BEGIN { print v * 100 }')"
  else
    echo "mesa: fader $pos/20: A $va, B $vb"
  fi
}

# El MIDI: aseqdump (del puerto del controlador, o del suyo) a una fifo de posiciones.
if [ "$midi" = si ]; then
  rm -f "$datos/midi"; mkfifo "$datos/midi"
  # (stdbuf: aseqdump escribe con printf, y a una fifo no suelta nada hasta llenar el búfer.)
  if [ -n "$puerto_midi" ]; then dump=(stdbuf -oL aseqdump -p "$puerto_midi"); else dump=(stdbuf -oL aseqdump); fi
  cc=${ESTUDIO_MESA_CC:-1}
  # (Por una fifo y no por una tubería: así su PID es el de aseqdump y al salir se para.)
  rm -f "$datos/aseqdump"; mkfifo "$datos/aseqdump"
  "${dump[@]}" </dev/null >"$datos/aseqdump" 2>"$datos/aseqdump.log" &
  pids+=($!)
  awk -v cc="$cc" '
      /Waiting for data at port/ { p = $0; sub(/^.*port /, "", p); sub(/\..*$/, "", p)
                                   print "mesa: MIDI: escucho en el puerto ALSA " p > "/dev/stderr"; next }
      /Control change/ && $0 ~ ("controller " cc ",") { v = $NF; printf "%d\n", int(v * 20 / 127 + 0.5); fflush() }' \
    <"$datos/aseqdump" >"$datos/midi" &
  pids+=($!)
  echo "mesa: MIDI: el CC $cc mueve el fader${puerto_midi:+ (de $puerto_midi)}" >&2
fi

enchufa a "${a[0]}" "${a[1]}"
enchufa b "${b[0]}" "${b[1]}"
manda

# Las teclas, y el MIDI si lo hay: cada uno manda posiciones o teclas a la misma cola.
cola="$datos/cola"
rm -f "$cola"; mkfifo "$cola"
exec 3<>"$cola"
# Las teclas, de la entrada de la mesa (un proceso en segundo plano, sin más, leería de /dev/null).
exec 5<&0
if [ "$midi" = si ]; then
  ( while read -r p; do echo "pos $p"; done <"$datos/midi" ) >&3 &
  pids+=($!)
fi
( while IFS= read -rsn1 k; do
    if [ "$k" = $'\e' ]; then read -rsn2 -t 0.05 k2; k+=${k2:-}; fi
    case "$k" in
      $'\e[D') echo izq ;; $'\e[C') echo der ;;
      a|b|q|[1-9]) echo "$k" ;;
    esac
  done; echo q ) <&5 >&3 &
pids+=($!)
# Los platos que aún no estaban (el estudio o .#recibir arrancan después): se enchufan al aparecer.
( while sleep 2; do echo mira; done ) >&3 &
pids+=($!)
while read -r orden <&3; do
  case "$orden" in
    izq) [ "$pos" -gt 0 ] && pos=$((pos - 1)) ;;
    der) [ "$pos" -lt 20 ] && pos=$((pos + 1)) ;;
    a) pos=0 ;; b) pos=20 ;;
    [1-9]) pos=$(( (orden - 1) * 20 / 8 )) ;;
    "pos "*) pos=${orden#pos }; [ "$pos" -le 20 ] || pos=20 ;;
    mira) enchufa a "${a[0]}" "${a[1]}"; enchufa b "${b[0]}" "${b[1]}"; continue ;;
    q) break ;;
    *) continue ;;
  esac
  manda
done

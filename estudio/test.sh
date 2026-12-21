#!/usr/bin/env bash
# test.sh: el estudio arranca, sin sonar. Es «nix run .#test».
#
# Levanta un JACK propio con el driver nulo (dummy: no hay tarjeta de sonido detrás), arranca SuperDirt contra él
# (superdirt.sh con ESTUDIO_AUDIO=jack y ESTUDIO_COMPROBAR) en puertos que no son los de un SuperDirt que esté
# sonando, y comprueba que dice «SuperDirt listo», que toca una nota de superpiano (MdaPiano, de sc3-plugins) y que
# no falta ningún UGen ni ningún instrumento.
#
# Para que no suene nada aunque la máquina tenga PipeWire con su JACK (en NixOS, LD_LIBRARY_PATH apunta a su libjack
# para todo el sistema): LD_LIBRARY_PATH solo con la libjack de jack2, XDG_RUNTIME_DIR en un temporal (la libjack de
# PipeWire no encontraría su servidor) y JACK_NO_START_SERVER (nadie arranca un JACK con la tarjeta de verdad).
# Sale con 0 si todo está, 1 si algo falta (con el registro) y 2 si el JACK de mentira no arranca.
set -uo pipefail
: "${ESTUDIO_LIBJACK:?se lanza con nix run .#test}"

tmp=$(mktemp -d)
jackd_pid=
sclang_pid=
limpia() {
  [ -z "$sclang_pid" ] || kill -- "-$sclang_pid" 2>/dev/null
  if [ -n "$jackd_pid" ]; then
    # Que el JACK de mentira salga del todo y sin dejar sus semáforos ni su enchufe en /dev/shm: si no, a las pocas pruebas jackd
    # dice «Too many servers already active».
    kill "$jackd_pid" 2>/dev/null
    for _ in $(seq 50); do kill -0 "$jackd_pid" 2>/dev/null || break; sleep 0.1; done
    kill -0 "$jackd_pid" 2>/dev/null && kill -9 "$jackd_pid" 2>/dev/null
    rm -f "/dev/shm/jack_sem.$(id -u)_${JACK_DEFAULT_SERVER}_"* "/dev/shm/jack_${JACK_DEFAULT_SERVER}_$(id -u)_"*
  fi
  rm -rf "$tmp"
}
trap limpia EXIT

export LD_LIBRARY_PATH="$ESTUDIO_LIBJACK"
export XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$XDG_RUNTIME_DIR"
export PIPEWIRE_REMOTE="$tmp/sin-pipewire"
export JACK_NO_START_SERVER=1
export JACK_DEFAULT_SERVER="estudio-prueba-$$"

jackd --no-realtime --name "$JACK_DEFAULT_SERVER" -d dummy -r 96000 -p 1024 >"$tmp/jackd.log" 2>&1 &
jackd_pid=$!
for _ in $(seq 50); do
  grep -q "JACK server starting" "$tmp/jackd.log" 2>/dev/null && break
  kill -0 "$jackd_pid" 2>/dev/null || break
  sleep 0.1
done
sleep 0.5
if ! kill -0 "$jackd_pid" 2>/dev/null || grep -q "not implemented" "$tmp/jackd.log"; then
  echo "test: el JACK de mentira no arranca:" >&2
  cat "$tmp/jackd.log" >&2
  exit 2
fi

export ESTUDIO_AUDIO=jack ESTUDIO_COMPROBAR=1
# La carpeta de datos, en el temporal: nada del estudio de la prueba cae en el .data de un estudio de verdad.
export ESTUDIO_DATA="$tmp/a"
mkdir -p "$ESTUDIO_DATA"
export ESTUDIO_PUERTO="${ESTUDIO_PUERTO_PRUEBA:-57130}" ESTUDIO_PUERTO_SCSYNTH="${ESTUDIO_PUERTO_SCSYNTH_PRUEBA:-57190}"
export ESTUDIO_ESTADO="$tmp/supercollider"
# En su propio grupo (setsid): si hay que cortarlo, se va con su scsynth. Se corta al primer ERROR de sclang (si no,
# sclang se queda esperando) o al pasarse de tiempo.
setsid superdirt-arranque >"$tmp/superdirt.log" 2>&1 &
sclang_pid=$!
limite=$((SECONDS + ${ESTUDIO_TIEMPO_PRUEBA:-300}))
cortado=
while kill -0 "$sclang_pid" 2>/dev/null; do
  if grep -qE "^(\^\^ )?ERROR:" "$tmp/superdirt.log"; then cortado="un ERROR de sclang"; break; fi
  if [ "$SECONDS" -ge "$limite" ]; then cortado="se ha pasado de tiempo"; break; fi
  sleep 1
done
if [ -n "$cortado" ]; then
  kill -- "-$sclang_pid" 2>/dev/null
  sleep 1
  kill -9 -- "-$sclang_pid" 2>/dev/null
fi
wait "$sclang_pid"
rc=$?

fallos=()
grep -q "SuperDirt listo" "$tmp/superdirt.log" || fallos+=("SuperDirt no ha dicho «listo»")
grep -q "estudio: comprobado" "$tmp/superdirt.log" || fallos+=("no ha llegado a tocar el superpiano")
# El motor, a 96 kHz (la del JACK de mentira): lo dice superdirt.scd al arrancar.
grep -q "estudio: scsynth a 96000 Hz" "$tmp/superdirt.log" || fallos+=("scsynth no va a 96 kHz")
grep -q "not installed" "$tmp/superdirt.log" && fallos+=("falta un UGen (not installed)")
grep -qi "instrument not found" "$tmp/superdirt.log" && fallos+=("falta un instrumento")
grep -q "FAILURE IN SERVER" "$tmp/superdirt.log" && fallos+=("scsynth ha fallado (FAILURE IN SERVER)")
[ -z "$cortado" ] || fallos+=("cortado: $cortado")
[ "$rc" -eq 0 ] || fallos+=("sclang ha salido con $rc")

grep -E "SuperDirt listo|estudio: comprobado|estudio: scsynth a|AVISO|estudio: muestras|estudio: instrumentos|JackDriver|not installed|FAILURE|ERROR" "$tmp/superdirt.log"
if [ "${#fallos[@]}" -gt 0 ]; then
  printf 'test: %s\n' "${fallos[@]}"
  echo "test: el registro entero:"
  cat "$tmp/superdirt.log"
  exit 1
fi
echo "test: el estudio arranca (SuperDirt, Dirt-Samples, sc3-plugins), sin sonar"

# El rack: SuperDirt otra vez (ahora se queda), el puente de ALSA a JACK para el MIDI (lo que en un escritorio hace
# PipeWire), Carla con el rack y los cables. Se toca una nota por capa como lo haría Tidal (/dirt/play) y se graba la
# salida del limitador: si no es silencio, la capa suena.
unset ESTUDIO_COMPROBAR
export ESTUDIO_ESTADO_RACK="$tmp/rack" ESTUDIO_PUERTO_RACK="${ESTUDIO_PUERTO_RACK_PRUEBA:-22762}" ESTUDIO_SALIDA="^system:playback_[12]$" ESTUDIO_CABLES_CADA=1
# El compás que suena (lo escribe SuperDirt) y la entrada de Tidal, en el temporal: los usan .#grabar y su prueba.
export ESTUDIO_COMPAS="$tmp/compas" ESTUDIO_TIDAL_IN="$tmp/tidal.in"
touch "$ESTUDIO_TIDAL_IN"
a2jmidid -j "$JACK_DEFAULT_SERVER" -e >"$tmp/a2j.log" 2>&1 &
a2j_pid=$!
setsid superdirt-arranque >"$tmp/superdirt2.log" 2>&1 &
sclang_pid=$!
setsid rack carla >"$tmp/carla.log" 2>&1 &
carla_pid=$!
# Con la traza (-v), FluidSynth apunta cada nota que le llega con su canal: así se ve que cada capa gm va por el suyo.
ESTUDIO_GM_TRAZA=1 setsid rack gm >"$tmp/gm.log" 2>&1 &
gm_pid=$!
setsid rack cables >"$tmp/cables.log" 2>&1 &
cables_pid=$!
limpia_rack() {
  for p in "$cables_pid" "$gm_pid" "$carla_pid" "$sclang_pid"; do kill -- "-$p" 2>/dev/null; done
  kill "$a2j_pid" 2>/dev/null
  sleep 1
  # Carla (Python) a veces no sale con la primera señal si el JACK se va a la vez: a la segunda, sin preguntar.
  for p in "$cables_pid" "$gm_pid" "$carla_pid" "$sclang_pid"; do kill -9 -- "-$p" 2>/dev/null; done
  limpia
}
trap limpia_rack EXIT
limite=$((SECONDS + ${ESTUDIO_TIEMPO_PRUEBA:-300}))
until grep -q "rack: cables listos" "$tmp/cables.log" 2>/dev/null; do
  if [ "$SECONDS" -ge "$limite" ] || ! kill -0 "$carla_pid" 2>/dev/null; then
    echo "test: el rack no llega a tener sus cables:"
    tail -n 20 "$tmp/carla.log" "$tmp/gm.log" "$tmp/cables.log" "$tmp/superdirt2.log" "$tmp/a2j.log"
    exit 1
  fi
  sleep 1
done
sleep 2
grep -E "estudio: instrumentos|rack: " "$tmp/superdirt2.log" "$tmp/carla.log" "$tmp/gm.log" "$tmp/cables.log" | sed 's|^[^:]*/||'
mal=0
inst=instrumentos; [ -f "$inst" ] || inst="$ESTUDIO_INSTRUMENTOS"
# Las capas de Surge XT y las de General MIDI (FluidSynth): todas, por la mezcla hasta el limitador.
# Una nota de la capa, grabada del limitador: su pico.
pico_de() {
  local wav="$tmp/$1.wav" rec_pid
  jack_rec -f "$wav" -d 2.5 limitador:"Output L" limitador:"Output R" </dev/null >/dev/null 2>&1 &
  rec_pid=$!
  sleep 0.3
  oscsend 127.0.0.1 "$ESTUDIO_PUERTO" /dirt/play sssfsfsfsisf s "$1" cps 0.5 cycle 0 delta 1.5 orbit 0 n 0
  wait "$rec_pid"
  sox "$wav" -n stat 2>&1 | awk '/Maximum amplitude/ { print $3 }'
}
while read -r capa; do
  pico=$(pico_de "$capa")
  # Una segunda vez si la primera sale muda: recién enchufada, una capa puede estar aún cargando su patch (pasaba
  # una vez de cada tantas con el bajo). Una capa rota sale muda las dos.
  awk -v p="${pico:-0}" 'BEGIN { exit !(p <= 0.01) }' && { sleep 1; pico=$(pico_de "$capa"); }
  if awk -v p="${pico:-0}" 'BEGIN { exit !(p > 0.01) }'; then
    echo "test: el rack suena con $capa (pico $pico)"
  else
    echo "test: el rack NO suena con $capa (pico ${pico:-?})"; mal=1
  fi
done < <(awk '($1 == "capa" || $1 == "gm") && NF > 2 { print $2 }' "$inst")
[ "$mal" -eq 0 ] || { tail -n 30 "$tmp/carla.log" "$tmp/gm.log" "$tmp/cables.log"; exit 1; }
echo "test: el rack suena por MIDI desde SuperDirt (Carla, Surge XT, FluidSynth y la mezcla), sin sonar"
# FluidSynth no va directo a los altavoces (se oiría sin pasar por la mezcla y .#rec no lo grabaría).
if jack_lsp -c gm: 2>/dev/null | grep -q "^ .*:playback_"; then
  echo "test: FluidSynth (gm) va directo a los altavoces:"; jack_lsp -c gm:; exit 1
fi
echo "test: FluidSynth (las capas gm) entra en la mezcla, no va directo a los altavoces"
# Nada entra en SuperDirt por sus entradas: con PipeWire, el gestor de sesión le enchufa el monitor de los altavoces
# (el audio del escritorio: avisos, una llamada) y acabaría en una grabación o en el directo. Se le enchufa la
# entrada de la tarjeta de mentira, a propósito, y cables tiene que quitarlo.
for n in 1 2; do jack_connect "system:capture_$n" "SuperCollider:in_$n" >/dev/null 2>&1; done
for _ in $(seq 10); do jack_lsp -c SuperCollider:in_ 2>/dev/null | grep -q "^ " || break; sleep 0.5; done
if jack_lsp -c SuperCollider:in_ 2>/dev/null | grep -q "^ "; then
  echo "test: a SuperDirt le entra audio por sus entradas:"; jack_lsp -c SuperCollider:in_; exit 1
fi
echo "test: nada entra en SuperDirt por sus entradas (ni el micro ni el audio del escritorio): cables lo desenchufa"
# Cada capa gm, por su canal (0, 1, 2… sin el 9): la traza de FluidSynth dice el canal de cada nota que le llega.
i=0
while read -r capa; do
  c=$(( i < 9 ? i : i + 1 )); i=$((i + 1))
  if grep -qE "noteon[[:space:]]+${c}[[:space:]]" "$tmp/gm.log"; then
    echo "test: la capa gm $capa suena por su canal MIDI ($c)"
  else
    echo "test: a FluidSynth no le llega ninguna nota por el canal $c (la capa gm $capa):"; grep -m 10 noteon "$tmp/gm.log"; exit 1
  fi
done < <(awk '$1 == "gm" && NF > 2 { print $2 }' "$inst")

# .#rec: graba la salida del estudio (el limitador) en estéreo; nunca una entrada de captura (el micro), ni antes de
# empezar ni si se la enchufan mientras graba.
wav="$tmp/rec.wav"
# Más de 10 s, con una nota cada 2: el final también tiene que sonar (antes, cables le quitaba el enlace al grabador
# a los 2 s y el resto era silencio).
setsid grabar "$wav" >"$tmp/rec.log" 2>&1 &
g=$!
sleep 1
for _ in 1 2 3 4 5 6; do
  oscsend 127.0.0.1 "$ESTUDIO_PUERTO" /dirt/play sssfsfsfsisf s arpegio cps 0.5 cycle 0 delta 1.5 orbit 0 n 0
  sleep 2
done
kill -INT -- "-$g"
wait "$g"; rc=$?
final=$(sox "$wav" -n trim 9 3 stat 2>&1 | awk '/Maximum amplitude/ { print $3 }')
if [ "$rc" -eq 0 ] && grep -q "grabado en estéreo" "$tmp/rec.log" && awk -v p="${final:-0}" 'BEGIN { exit !(p > 0.01) }'; then
  echo "test: rec graba la salida del estudio en estéreo ($(grep -o "L pico.*" "$tmp/rec.log"))"
  echo "test: rec graba más de 10 s y suena también al final (pico $final entre 9 y 12 s)"
else
  echo "test: rec NO graba bien la salida del estudio (sale con $rc; pico entre 9 y 12 s: ${final:-?}):"
  cat "$tmp/rec.log"; exit 1
fi
if [ "$(printf 'X:playback_FL\nX:playback_LFE\nX:playback_FR\n' | rack estereo | paste -sd' ')" = "X:playback_FL X:playback_FR" ]; then
  echo "test: la salida estéreo es FL y FR, nunca el LFE"
else
  echo "test: la salida estéreo no es FL y FR: $(printf 'X:playback_FL\nX:playback_LFE\nX:playback_FR\n' | rack estereo)"; exit 1
fi
ESTUDIO_REC_PUERTOS="system:capture_1,system:capture_2" timeout -s INT 6 grabar "$tmp/micro.wav" >"$tmp/rec2.log" 2>&1; rc=$?
if [ "$rc" -eq 1 ] && grep -q "entrada de captura" "$tmp/rec2.log" && [ ! -e "$tmp/micro.wav" ]; then
  echo "test: rec se niega a grabar una entrada de captura"
else
  echo "test: rec graba una entrada de captura (sale con $rc):"; cat "$tmp/rec2.log"; exit 1
fi
setsid timeout -s INT 12 env ESTUDIO_REC_VIGILA=8 grabar "$tmp/colado.wav" >"$tmp/rec3.log" 2>&1 &
g=$!
for _ in $(seq 50); do jack_lsp | grep -q "^jackrec" && break; sleep 0.1; done
sleep 0.5
jack_connect system:capture_1 "$(jack_lsp | grep -m1 "^jackrec[^:]*:input1$")"
wait "$g"; rc=$?
if [ "$rc" -eq 1 ] && grep -q "le llega «system:capture_1»" "$tmp/rec3.log" && [ ! -e "$tmp/colado.wav" ]; then
  echo "test: rec para y borra si le enchufan una entrada de captura mientras graba"
else
  echo "test: rec sigue grabando con una entrada de captura enchufada (sale con $rc):"; cat "$tmp/rec3.log"
  kill -INT -- "-$g" 2>/dev/null; exit 1
fi

# .#grabar: una canción de 20 compases (la cabecera lo dice) que empieza a sonar a los 2 s; las notas las manda la
# prueba como lo haría Tidal (/dirt/play con su ciclo), un compás por segundo. Mientras suena, el pane del compás dice
# compás, tempo y sección; y grabar para sola tras el compás 20, quita el silencio del principio, masteriza y da el
# ogg. Son 20 s para que ffmpeg tarde más de medio segundo en medir y masterizar: es cuando lee de la entrada si la
# tiene (si tarda menos, ni la mira, y la prueba no vería si se la come).
cat >"$tmp/corta.tidal" <<'TIDAL'
-- Corta (la de la prueba de .#grabar)
-- 20 compases:
--   0-9   UNO: el principio
--   10-19 DOS: el final
TIDAL
echo 'setcps (240/60/4)' >>"$tmp/corta.tidal"
toca='sleep 2; for c in $(seq 0 19); do oscsend 127.0.0.1 "$ESTUDIO_PUERTO" /dirt/play sssfsfsfsisf s arpegio cps 1 cycle "$c" delta 0.8 orbit 0 n 0; sleep 1; done'
# Con una entrada que trae más líneas detrás (como un «ssh host bash -s <<EOF»): grabar no se las come (ffmpeg lee de
# la entrada si la tiene); lo que no lee se queda para quien venga después (aquí, el cat).
printf 'echo lo-de-detras-1\necho lo-de-detras-2\n' >"$tmp/detras"
(
  ESTUDIO_GRABAR_TOCA="$toca" setsid timeout 90 grabar-cancion "$tmp/corta.tidal" -o "$tmp/corta.ogg" --cola 1 --pistas \
    >"$tmp/grabar.log" 2>&1
  r=$?
  cat >"$tmp/sobra"
  exit "$r"
) <"$tmp/detras" &
g=$!
inicio=$SECONDS
sleep 4.5
linea=$(compas linea "$tmp/corta.tidal")
wait "$g"; rc=$?
dura=$((SECONDS - inicio))
echo "test: el pane del compás dice: $linea"
case "$linea" in
  "compás "[0-3]"/20 · 240 BPM · "*"UNO"*) ;;
  *) echo "test: el pane del compás NO dice el compás, el tempo y la sección"; exit 1 ;;
esac
quito=$(sed -n 's/^grabar: quito \([0-9.]*\) s de silencio.*/\1/p' "$tmp/grabar.log")
if [ "$rc" -eq 0 ] && grep -q "^grabar: masterizado" "$tmp/grabar.log" && [ -s "$tmp/corta.ogg" ] &&
   awk -v q="${quito:-0}" 'BEGIN { exit !(q >= 1.5) }' && [ "$dura" -le 36 ]; then
  echo "test: grabar para sola tras el último compás (en $dura s), quita ${quito} s de silencio del principio y masteriza"
  grep -E "^grabar: (sonoridad|L:)" "$tmp/grabar.log" | sed 's/^/test: /'
else
  echo "test: grabar NO graba la canción de punta a punta (sale con $rc en $dura s; quita ${quito:-?} s):"
  cat "$tmp/grabar.log"; exit 1
fi
if cmp -s "$tmp/detras" "$tmp/sobra"; then
  echo "test: grabar no se come la entrada (lo que viene detrás en un «bash -s <<EOF» sigue ahí)"
else
  echo "test: grabar se come la entrada: de «$(paste -sd'|' "$tmp/detras")» queda «$(paste -sd'|' "$tmp/sobra" 2>/dev/null)»"; exit 1
fi
# --pistas: una pista por capa, grabada a la vez que la salida y recortada igual. Las notas van solo al arpegio: su
# pista suena, la del bajo es silencio, y todas duran lo que la salida recortada.
pistas="$ESTUDIO_DATA/grabar/corta-pistas"
pico_de() { sox "$1" -n stat 2>&1 | awk '/Maximum amplitude/ { print $3 + 0 }'; }
dura_de() { soxi -D "$1" 2>/dev/null; }
salida_dura=$(dura_de "$ESTUDIO_DATA/grabar/corta-recortado.wav")
mal=""
for p in arpegio bajo colchon melodia; do
  [ -f "$pistas/$p.wav" ] || mal+=" falta $p.wav;"
  awk -v a="$(dura_de "$pistas/$p.wav")" -v b="$salida_dura" 'BEGIN { exit !(a - b < 0.01 && b - a < 0.01) }' ||
    mal+=" $p dura $(dura_de "$pistas/$p.wav") (la salida, $salida_dura);"
done
pa=$(pico_de "$pistas/arpegio.wav") pb=$(pico_de "$pistas/bajo.wav")
awk -v a="${pa:-0}" -v b="${pb:-1}" 'BEGIN { exit !(a > 0.01 && b < 0.001) }' || mal+=" pico del arpegio ${pa:-?}, del bajo ${pb:-?};"
if [ -z "$mal" ]; then
  echo "test: grabar --pistas da una pista por capa, igual de larga que la salida: el arpegio suena (pico $pa) y el bajo, no"
else
  echo "test: grabar --pistas:$mal"; ls -la "$pistas"; grep "pista" "$tmp/grabar.log"; exit 1
fi

# Dos platos a la vez: un segundo estudio (ESTUDIO_PLATO=b: sus puertos, su carpeta y «-b» en sus nombres de JACK)
# en el mismo JACK y con el primero sonando. Cada uno suena por su limitador y solo por el suyo: ni su MIDI ni su audio
# van al otro (los dos sclang se llaman «SuperCollider» en ALSA: el rack de cada plato coge el MIDI del suyo por su PID).
mkdir -p "$tmp/b"
# El entorno del plato b, como prefijo de cada orden (no una función: una función en segundo plano va en una subshell, y
# su $! no sería el grupo de setsid que hay que cortar al acabar).
plato_b=(env ESTUDIO_PLATO=b ESTUDIO_DATA="$tmp/b" ESTUDIO_PUERTO=$((ESTUDIO_PUERTO + 10))
  ESTUDIO_PUERTO_SCSYNTH=$((ESTUDIO_PUERTO_SCSYNTH + 10)) ESTUDIO_PUERTO_RACK=$((ESTUDIO_PUERTO_RACK + 10))
  ESTUDIO_ESTADO="$tmp/b/supercollider" ESTUDIO_ESTADO_RACK="$tmp/b/rack" ESTUDIO_COMPAS="$tmp/b/compas"
  ESTUDIO_TIDAL_IN="$tmp/b/tidal.in")
puerto_b=$((ESTUDIO_PUERTO + 10))
"${plato_b[@]}" setsid superdirt-arranque >"$tmp/b/superdirt.log" 2>&1 &
b_sclang=$!
"${plato_b[@]}" setsid rack carla >"$tmp/b/carla.log" 2>&1 &
b_carla=$!
"${plato_b[@]}" setsid rack gm >"$tmp/b/gm.log" 2>&1 &
b_gm=$!
"${plato_b[@]}" setsid rack cables >"$tmp/b/cables.log" 2>&1 &
b_cables=$!
limpia_platos() {
  for p in "$b_cables" "$b_gm" "$b_carla" "$b_sclang"; do kill -- "-$p" 2>/dev/null; done
  sleep 1
  for p in "$b_cables" "$b_gm" "$b_carla" "$b_sclang"; do kill -9 -- "-$p" 2>/dev/null; done
  limpia_rack
}
trap limpia_platos EXIT
limite=$((SECONDS + ${ESTUDIO_TIEMPO_PRUEBA:-300}))
until grep -q "rack: cables listos" "$tmp/b/cables.log" 2>/dev/null; do
  if [ "$SECONDS" -ge "$limite" ] || ! kill -0 "$b_carla" 2>/dev/null; then
    echo "test: el plato b no llega a tener sus cables:"
    tail -n 20 "$tmp/b/carla.log" "$tmp/b/gm.log" "$tmp/b/cables.log" "$tmp/b/superdirt.log"
    exit 1
  fi
  sleep 1
done
sleep 2
for c in SuperCollider-b gm-b limitador-b; do
  jack_lsp | grep -q "^$c:" || { echo "test: el plato b no tiene su cliente $c en JACK"; jack_lsp | sed 's/:.*//' | sort -u; exit 1; }
done
echo "test: el plato b arranca al lado del a (SuperDirt en $puerto_b, SuperCollider-b, gm-b, el rack con «-b»)"
# Una nota de la capa por el SuperDirt de un plato; se graban los dos limitadores a la vez: «pico del a<tab>pico del b».
picos_de() {
  local wav="$tmp/platos-$1-$2.wav" rec_pid a b
  jack_rec -f "$wav" -d 2.5 limitador:"Output L" limitador:"Output R" limitador-b:"Output L" limitador-b:"Output R" \
    </dev/null >/dev/null 2>&1 &
  rec_pid=$!
  sleep 0.3
  oscsend 127.0.0.1 "$3" /dirt/play sssfsfsfsisf s "$1" cps 0.5 cycle 0 delta 1.5 orbit 0 n 0
  wait "$rec_pid"
  a=$(sox "$wav" -n remix 1,2 stat 2>&1 | awk '/Maximum amplitude/ { print $3 }')
  b=$(sox "$wav" -n remix 3,4 stat 2>&1 | awk '/Maximum amplitude/ { print $3 }')
  printf '%s\t%s\n' "${a:-0}" "${b:-0}"
}
for plato in b a; do
  if [ "$plato" = a ]; then p=$ESTUDIO_PUERTO; else p=$puerto_b; fi
  # Al pasar al a, que se apague la cola de la sala del b (su última nota): si no, se contaría como sonido del a en
  # el limitador del b.
  [ "$plato" = b ] || sleep 8
  while read -r capa; do
    IFS=$'\t' read -r pa pb < <(picos_de "$capa" "$plato" "$p")
    if [ "$plato" = a ]; then suyo=$pa otro=$pb; else suyo=$pb otro=$pa; fi
    if awk -v p="$suyo" 'BEGIN { exit !(p <= 0.01) }'; then
      sleep 1; IFS=$'\t' read -r pa pb < <(picos_de "$capa" "$plato" "$p")
      if [ "$plato" = a ]; then suyo=$pa otro=$pb; else suyo=$pb otro=$pa; fi
    fi
    if awk -v s="$suyo" -v o="$otro" 'BEGIN { exit !(s > 0.01 && o < 0.001) }'; then
      echo "test: plato $plato, $capa: suena por su limitador (pico $suyo) y no por el del otro"
    else
      echo "test: plato $plato, $capa: por su limitador pico $suyo, por el del otro pico $otro (tiene que sonar solo por el suyo)"
      tail -n 20 "$tmp/b/cables.log" "$tmp/cables.log"; exit 1
    fi
  done < <(awk '($1 == "capa" || $1 == "gm") && NF > 2 { print $2 }' "$inst")
done
echo "test: dos platos a la vez sin pisarse: cada uno, con su MIDI, su rack y su limitador"
# .#rec en el plato b graba su limitador (limitador-b), no el del a.
"${plato_b[@]}" setsid timeout -s INT 4 grabar "$tmp/b/rec.wav" >"$tmp/b/rec.log" 2>&1 &
g=$!
sleep 1
oscsend 127.0.0.1 "$puerto_b" /dirt/play sssfsfsfsisf s arpegio cps 0.5 cycle 0 delta 1.5 orbit 0 n 0
wait "$g"
if grep -q "grabando «limitador-b:Output L» y «limitador-b:Output R»" "$tmp/b/rec.log" && grep -q "grabado en estéreo" "$tmp/b/rec.log"; then
  echo "test: rec del plato b graba su limitador (limitador-b), en estéreo"
else
  echo "test: rec del plato b no graba su limitador:"; cat "$tmp/b/rec.log"; exit 1
fi

# Ableton Link (ESTUDIO_LINK=1): dos Tidal con Link comparten el tempo (el segundo coge el del primero al entrar); sin
# Link, un Tidal no lo sigue (Link va apagado por defecto: un estudio no arrastra el tempo de otro sin pedirlo). Solo
# Tidal, sin sonar: manda a puertos donde no escucha nadie.
tidal_con() {
  # tidal_con PUERTO LINK ÓRDENES ESPERA QUEDA: un Tidal que, tras ESPERA s, hace sus órdenes y sale QUEDA s después.
  ( sleep "$4"; printf '%s\n' "$3"; sleep "$5"; echo ':quit' ) |
    ESTUDIO_PUERTO="$1" ESTUDIO_PUERTO_TIDAL=$(($1 - 51000)) ESTUDIO_LINK="$2" \
      timeout 120 "$ESTUDIO_GHCI" -ignore-dot-ghci -ghci-script "$ESTUDIO_BOOT" 2>&1
}
cps='getcps >>= putStrLn . ("cps " ++) . show . (fromRational :: Rational -> Double)'
tidal_con $((ESTUDIO_PUERTO + 300)) 1 "setcps 0.6" 0 30 >"$tmp/link-a.log" &
link_a=$!
sleep 8
tidal_con $((ESTUDIO_PUERTO + 301)) 1 "$cps" 4 2 >"$tmp/link-b.log"
tidal_con $((ESTUDIO_PUERTO + 302)) 0 "$cps" 4 2 >"$tmp/link-c.log"
wait "$link_a"
con=$(sed -n 's/.*cps \([0-9.]*\).*/\1/p' "$tmp/link-b.log" | head -1)
sin=$(sed -n 's/.*cps \([0-9.]*\).*/\1/p' "$tmp/link-c.log" | head -1)
if awk -v c="${con:-0}" -v s="${sin:-0}" 'BEGIN { exit !(c > 0.59 && c < 0.61 && (s < 0.59 || s > 0.61)) }'; then
  echo "test: con Link, dos Tidal comparten el tempo (el segundo coge el del primero: cps $con); sin Link, no (cps $sin)"
else
  echo "test: Link: el Tidal con Link tiene cps ${con:-?} (el otro puso 0.6) y el de sin Link ${sin:-?} (no tiene que seguirlo)"
  tail -n 5 "$tmp/link-a.log" "$tmp/link-b.log" "$tmp/link-c.log"; exit 1
fi

# .#tocar --una-vez y --desde N, con un Tidal de verdad que lee la entrada (como el del panel) y el SuperDirt del plato
# a: una canción de 4 compases a 240 BPM (un compás por segundo). --una-vez acaba sola tras el último compás y manda
# «hush»; --desde 2 empieza en el compás 2 (setCycle 2) y acaba dos compases antes. Los tiempos, con holgura: Tidal
# manda las notas por delante (su latencia) y el final se calcula con el compás que apunta SuperDirt al recibirlas.
printf '%s\n' "-- 4 compases · 240 BPM" "setcps (240/60/4)" 'd1 $ s "superpiano" # n "c"' >"$tmp/cuatro.tidal"
touch "$ESTUDIO_TIDAL_IN"
tail -n0 -F --pid=$$ "$ESTUDIO_TIDAL_IN" 2>/dev/null |
  ESTUDIO_PUERTO_TIDAL=$((ESTUDIO_PUERTO - 51000 + 350)) timeout 120 "$ESTUDIO_GHCI" -ignore-dot-ghci -ghci-script "$ESTUDIO_BOOT" \
  >"$tmp/tidal-tocar.log" 2>&1 &
tidal_tocar=$!
# Lo que escribe el arranque sale mezclado con lo de Tidal: el final de la carga es «Loaded GHCi configuration».
for _ in $(seq 300); do grep -q "Loaded GHCi configuration" "$tmp/tidal-tocar.log" && break; sleep 0.1; done
# Antes, otra canción que se para en el compás 0: la de la prueba vuelve a empezar en el 0 y SuperDirt tiene que
# apuntarlo igual (si solo apuntara los compases nuevos, --una-vez no la vería empezar).
printf '%s\n' 'setcps 1' 'd1 $ s "superpiano" # n "c" # gain 0.5' resetCycles >>"$ESTUDIO_TIDAL_IN"
# A 1 compás por segundo: en 4 s, el compás 0 que queda apuntado ya no suena (compas.sh ahora no dice nada).
sleep 0.5; echo hush >>"$ESTUDIO_TIDAL_IN"; sleep 4
tocar_una() {
  local t0 r
  t0=$(date +%s.%N)
  tocar "$tmp/cuatro.tidal" "$@" >"$tmp/tocar.log" 2>&1; r=$?
  awk -v a="$t0" -v b="$(date +%s.%N)" -v r="$r" 'BEGIN { printf "%d %.1f\n", r, b - a }'
}
read -r rc_toda dura_toda < <(tocar_una --una-vez)
hush_toda=$(tail -n 1 "$ESTUDIO_TIDAL_IN")
read -r rc_desde dura_desde < <(tocar_una --una-vez --desde 2)
desde=$(tail -n 2 "$ESTUDIO_TIDAL_IN" | tr '\n' ' ')
kill "$tidal_tocar" 2>/dev/null
if [ "$rc_toda" -eq 0 ] && [ "$hush_toda" = hush ] && awk -v d="$dura_toda" 'BEGIN { exit !(d >= 3 && d < 9) }'; then
  echo "test: tocar --una-vez toca la canción una vez y para sola ($dura_toda s para 4 compases)"
else
  echo "test: tocar --una-vez: sale con $rc_toda en $dura_toda s y lo último es «$hush_toda» (tenía que acabar en hush tras 4 compases)"
  cat "$tmp/tocar.log"; tail -n 8 "$tmp/tidal-tocar.log"
  echo "(el compás que apunta SuperDirt, $ESTUDIO_COMPAS: «$(cat "$ESTUDIO_COMPAS" 2>/dev/null)»)"; tail -n 5 "$tmp/superdirt.log"; exit 1
fi
if [ "$rc_desde" -eq 0 ] && [ "$desde" = "setCycle 2 hush " ] &&
   awk -v d="$dura_desde" -v t="$dura_toda" 'BEGIN { exit !(d >= 1 && d <= t - 1) }'; then
  echo "test: tocar --desde 2 empieza en el compás 2 ($dura_desde s para los 2 que quedan)"
else
  echo "test: tocar --desde 2: sale con $rc_desde en $dura_desde s (la entera, $dura_toda s) y acaba en «$desde»"
  cat "$tmp/tocar.log"; exit 1
fi

# .#enviar y .#recibir: dos PipeWire de mentira (estudio/red-prueba.conf, sin tarjeta, cada uno con su
# PIPEWIRE_RUNTIME_DIR y un WirePlumber sin hardware), uno manda y el otro recibe por ROC en 127.0.0.1. Lo que se
# manda es un tono (en vez del limitador, ESTUDIO_ENVIAR_PUERTOS); lo que se le enchufa de más al envío (un «micro»),
# fuera; y una IP que no es de una red privada, nada.
red_pids=()
# Su carpeta, corta: la ruta del enchufe de PipeWire no puede pasar de 108 caracteres.
red=$(mktemp -d /tmp/estudio-red.XXXXXX)
limpia_red() {
  for p in "${red_pids[@]}"; do kill "$p" 2>/dev/null; done
  # Solo los suyos: un «wait» sin más esperaría también al JACK y al estudio, que se paran después (se colgaría).
  wait "${red_pids[@]}" 2>/dev/null
  rm -rf "$red"
  limpia_platos
}
trap limpia_red EXIT
export ESTUDIO_PUERTO_RED=$((ESTUDIO_PUERTO + 400))
# (PIPEWIRE_REMOTE, el de su carpeta: el de arriba apunta a ninguna parte para que nada llegue al PipeWire del sistema.)
en() { local x=$1; shift; PIPEWIRE_RUNTIME_DIR="$red/$x" PIPEWIRE_REMOTE=pipewire-0 ESTUDIO_DATA="$red/$x/datos" "$@"; }
for x in a b; do
  mkdir -p "$red/$x/estado" "$red/$x/config" "$red/$x/datos"
  en "$x" pipewire -c "$ESTUDIO_RED_PRUEBA_CONF" >"$red/$x/pipewire.log" 2>&1 &
  red_pids+=($!)
done
sleep 1
for x in a b; do
  en "$x" env XDG_STATE_HOME="$red/$x/estado" XDG_CONFIG_HOME="$red/$x/config" DBUS_SESSION_BUS_ADDRESS=disabled: \
    wireplumber -p policy >"$red/$x/wireplumber.log" 2>&1 &
  red_pids+=($!)
done
sleep 1
if salida=$(en a red enviar 203.0.113.7 2>&1); then
  echo "test: enviar manda a una IP pública (203.0.113.7): $salida"; exit 1
fi
case "$salida" in
  *"no es una IP de una red privada"*) echo "test: enviar no manda fuera de la red privada (203.0.113.7)" ;;
  *) echo "test: enviar con 203.0.113.7 no dice por qué no manda: $salida"; exit 1 ;;
esac
sox -n -r 48000 -c 2 -b 16 "$red/tono.wav" synth 15 sine 440 vol 0.5
sox -n -r 48000 -c 2 -b 16 "$red/micro.wav" synth 15 sine 1000 vol 0.5
en b red recibir 127.0.0.1 --sin-conectar >"$red/recibir.log" 2>&1 &
red_pids+=($!)
en a pw-cat --playback -P '{ node.autoconnect = false node.name = tono }' "$red/tono.wav" >"$red/tono.log" 2>&1 &
red_pids+=($!)
en a pw-cat --playback -P '{ node.autoconnect = false node.name = micro }' "$red/micro.wav" >"$red/micro.log" 2>&1 &
red_pids+=($!)
for _ in $(seq 50); do
  en a pw-link -o 2>/dev/null | grep -qxF "micro:output_FR" && en a pw-link -o 2>/dev/null | grep -qxF "tono:output_FR" && grep -q "^recibir: escucho" "$red/recibir.log" && break
  sleep 0.1
done
en a env ESTUDIO_ENVIAR_PUERTOS="tono:output_FL,tono:output_FR" red enviar 127.0.0.1 >"$red/enviar.log" 2>&1 &
red_pids+=($!)
for _ in $(seq 50); do grep -q "^enviar: mando" "$red/enviar.log" && break; sleep 0.1; done
if ! grep -q "^enviar: mando" "$red/enviar.log"; then
  echo "test: enviar no arranca:"; tail -n 5 "$red/enviar.log" "$red/recibir.log"; exit 1
fi
en a pw-link micro:output_FL estudio-enviar:send_FL >/dev/null 2>&1
en b pw-record -P '{ node.autoconnect = false node.name = grabador }' --channels 2 "$red/llega.wav" >"$red/grabador.log" 2>&1 &
grabador=$!
red_pids+=("$grabador")
for _ in $(seq 50); do en b pw-link -i 2>/dev/null | grep -qxF "grabador:input_FR" && break; sleep 0.1; done
en b pw-link estudio-recibir:receive_FL grabador:input_FL >/dev/null 2>&1
en b pw-link estudio-recibir:receive_FR grabador:input_FR >/dev/null 2>&1
sleep 5
kill "$grabador" 2>/dev/null; wait "$grabador" 2>/dev/null
if grep -qF "enviar: desenchufo micro:output_FL -> estudio-enviar:send_FL" "$red/enviar.log" &&
   ! en a pw-link -l 2>/dev/null | grep -A3 -xF "estudio-enviar:send_FL" | grep -qF "micro:"; then
  echo "test: enviar desenchufa lo que no es el limitador (un micro enchufado a mano)"
else
  echo "test: enviar deja que le enchufen un micro:"; cat "$red/enviar.log"; en a pw-link -l; exit 1
fi
# Los últimos segundos (tras desenchufar el micro): solo el tono, a 0.5; con el micro dentro, cerca de 1.
pico=$(sox "$red/llega.wav" -n trim 2 stat 2>&1 | awk '/^Maximum amplitude/ { print $3 }')
if awk -v p="${pico:-0}" 'BEGIN { exit !(p > 0.3 && p < 0.7) }'; then
  echo "test: enviar y recibir: el audio llega por la red (ROC, pico $pico)"
else
  echo "test: enviar y recibir: no llega el tono solo (pico ${pico:-?}; tiene que ser 0.5):"; tail -n 5 "$red/enviar.log" "$red/recibir.log" "$red/b/datos/red/recibir.log"; exit 1
fi
# .#mesa, en el PipeWire de mentira de antes (el a): dos platos (dos tonos: el A a 0.5 y el B a 0.25), un altavoz de
# mentira (un null sink, Audio/Sink) y el plato A enchufado directo a él. Con la mesa abierta, el A va por la mesa y no
# directo; «b» deja solo el B en el altavoz; el mando MIDI (CC 1 a 64) pone el fader en el centro; y al salir, el A
# vuelve a ir directo al altavoz.
sox -n -r 48000 -c 2 -b 16 "$red/plato-a.wav" synth 40 sine 440 vol 0.5
sox -n -r 48000 -c 2 -b 16 "$red/plato-b.wav" synth 40 sine 1000 vol 0.25
en a pw-cli create-node adapter '{ factory.name = support.null-audio-sink node.name = altavoz media.class = Audio/Sink
  audio.position = [ FL FR ] object.linger = true monitor.channel-volumes = true }' >/dev/null 2>&1
for x in a b; do
  en a pw-cat --playback -P "{ node.autoconnect = false node.name = plato-$x }" "$red/plato-$x.wav" >"$red/plato-$x.log" 2>&1 &
  red_pids+=($!)
done
for _ in $(seq 50); do en a pw-link -o 2>/dev/null | grep -qxF "plato-b:output_FR" && break; sleep 0.1; done
en a pw-link plato-a:output_FL altavoz:playback_FL >/dev/null 2>&1
en a pw-link plato-a:output_FR altavoz:playback_FR >/dev/null 2>&1
directo_a() { en a pw-link -l 2>/dev/null | grep -A4 -xF "plato-a:output_FL" | grep -qF -- "|-> altavoz:playback_FL"; }
directo_a || { echo "test: mesa: no puedo enchufar el plato A al altavoz de mentira"; en a pw-link -l; exit 1; }
rm -f "$red/teclas"; mkfifo "$red/teclas"
exec 4<>"$red/teclas"
en a env ESTUDIO_MESA_A="plato-a:output_FL,plato-a:output_FR" ESTUDIO_MESA_B="plato-b:output_FL,plato-b:output_FR" \
  mesa --midi <"$red/teclas" >"$red/mesa.log" 2>&1 &
mesa_pid=$!
red_pids+=("$mesa_pid")
espera_mesa() { for _ in $(seq 50); do grep -qF "$1" "$red/mesa.log" && return 0; sleep 0.1; done; return 1; }
# Lo que suena en el altavoz de mentira (su monitor), 2 s: la frecuencia y el pico.
escucha() {
  local w="$red/escucha-$1.wav" g
  en a pw-record -P "{ node.autoconnect = false node.name = escucha-$1 }" --channels 2 "$w" >/dev/null 2>&1 &
  g=$!
  for _ in $(seq 50); do en a pw-link -i 2>/dev/null | grep -qxF "escucha-$1:input_FL" && break; sleep 0.1; done
  en a pw-link altavoz:monitor_FL "escucha-$1:input_FL" >/dev/null 2>&1
  en a pw-link altavoz:monitor_FR "escucha-$1:input_FR" >/dev/null 2>&1
  sleep 2.5; kill "$g" 2>/dev/null; wait "$g" 2>/dev/null
  sox "$w" -n trim 0.5 stat 2>&1 | awk '/Maximum amplitude/ { print $3 + 0 }'
}
if ! espera_mesa "mesa: fader 0/20: A 1.000, B 0.000"; then
  echo "test: mesa no arranca:"; cat "$red/mesa.log"; exit 1
fi
sleep 1
if directo_a; then echo "test: mesa: el plato A sigue directo al altavoz con la mesa abierta"; en a pw-link -l; exit 1; fi
pico=$(escucha a)
if awk -v p="$pico" 'BEGIN { exit !(p > 0.4 && p < 0.6) }'; then
  echo "test: mesa: con el fader en A, en el altavoz suena el plato A (pico $pico) y no va directo, sino por la mesa"
else
  echo "test: mesa: con el fader en A, en el altavoz el pico es $pico (tenía que ser 0.5, el A solo)"; cat "$red/mesa.log"; exit 1
fi
echo b >&4
espera_mesa "mesa: fader 20/20: A 0.000, B 1.000" || { echo "test: mesa: «b» no mueve el fader:"; cat "$red/mesa.log"; exit 1; }
sleep 0.5
pico=$(escucha b)
if awk -v p="$pico" 'BEGIN { exit !(p > 0.15 && p < 0.35) }'; then
  echo "test: mesa: con «b», solo el plato B (pico $pico)"
else
  echo "test: mesa: con «b», en el altavoz el pico es $pico (tenía que ser 0.25, el B solo)"; cat "$red/mesa.log"; exit 1
fi
puerto_midi=""
for _ in $(seq 50); do
  puerto_midi=$(sed -n 's/^mesa: MIDI: escucho en el puerto ALSA //p' "$red/mesa.log" | head -1)
  [ -n "$puerto_midi" ] && break; sleep 0.1
done
aseqsend -p "$puerto_midi:0" "B0 01 40" >/dev/null 2>&1
if espera_mesa "mesa: fader 10/20: A 0.707, B 0.707"; then
  echo "test: mesa: el mando MIDI (CC 1) mueve el fader: al centro, A y B a 0.707"
else
  echo "test: mesa: el mando MIDI no mueve el fader (puerto ${puerto_midi:-?}):"; cat "$red/mesa.log"; exit 1
fi
echo q >&4
for _ in $(seq 50); do kill -0 "$mesa_pid" 2>/dev/null || break; sleep 0.1; done
exec 4>&-
if kill -0 "$mesa_pid" 2>/dev/null; then echo "test: mesa: «q» no la cierra"; exit 1; fi
if directo_a; then
  echo "test: mesa: al salir, el plato A vuelve a ir directo al altavoz"
else
  echo "test: mesa: al salir, el plato A no vuelve al altavoz"; en a pw-link -l; exit 1
fi

# .#rack -- --probar PATCH, en otro PipeWire de mentira (el c, con un altavoz de mentira y nada más): un patch de Surge
# XT que no existe sale con 2 y dice otros parecidos; uno que sí, carga ese patch y suena (arpegio y acorde) en el
# altavoz, por el ALSA de PipeWire.
mkdir -p "$red/c/estado" "$red/c/config" "$red/c/datos"
en c pipewire -c "$ESTUDIO_RED_PRUEBA_CONF" >"$red/c/pipewire.log" 2>&1 &
red_pids+=($!)
sleep 1
en c env XDG_STATE_HOME="$red/c/estado" XDG_CONFIG_HOME="$red/c/config" DBUS_SESSION_BUS_ADDRESS=disabled: \
  wireplumber -p policy >"$red/c/wireplumber.log" 2>&1 &
red_pids+=($!)
sleep 1
en c pw-cli create-node adapter '{ factory.name = support.null-audio-sink node.name = altavoz media.class = Audio/Sink
  audio.position = [ FL FR ] object.linger = true monitor.channel-volumes = true }' >/dev/null 2>&1
if salida=$(en c rack probar "Keys/DX EPP" 2>&1); then
  echo "test: rack --probar con un patch que no existe no falla: $salida"; exit 1
fi
case "$salida" in
  *"no existe en Surge XT"*"Keys/DX EP"*) echo "test: rack --probar: un patch que no existe sale con error y dice los parecidos" ;;
  *) echo "test: rack --probar con un patch que no existe no dice cuáles hay: $salida"; exit 1 ;;
esac
en c pw-record -P '{ node.autoconnect = false node.name = escucha }' --channels 2 "$red/probar.wav" >/dev/null 2>&1 &
grabador=$!
red_pids+=("$grabador")
for _ in $(seq 50); do en c pw-link -i 2>/dev/null | grep -qxF "escucha:input_FR" && break; sleep 0.1; done
en c pw-link altavoz:monitor_FL escucha:input_FL >/dev/null 2>&1
en c pw-link altavoz:monitor_FR escucha:input_FR >/dev/null 2>&1
en c rack probar "Keys/DX EP" >"$red/probar.log" 2>&1; rc=$?
kill "$grabador" 2>/dev/null; wait "$grabador" 2>/dev/null
pico=$(sox "$red/probar.wav" -n stat 2>&1 | awk '/Maximum amplitude/ { print $3 + 0 }')
if [ "$rc" -eq 0 ] && grep -qF "rack: suena «Keys/DX EP»" "$red/probar.log" &&
   grep -qE "Loaded patch +: .*/Keys/DX EP\.fxp$" "$ESTUDIO_ESTADO_RACK/probar/surge.log" &&
   awk -v p="$pico" 'BEGIN { exit !(p > 0.05) }'; then
  echo "test: rack --probar \"Keys/DX EP\" carga ese patch y suena en el altavoz (pico $pico)"
else
  echo "test: rack --probar \"Keys/DX EP\": sale con $rc y el pico es ${pico:-?}:"; cat "$red/probar.log"
  tail -n 8 "$ESTUDIO_ESTADO_RACK/probar/surge.log"; exit 1
fi

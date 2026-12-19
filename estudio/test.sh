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
  [ -z "$jackd_pid" ] || kill "$jackd_pid" 2>/dev/null
  rm -rf "$tmp"
}
trap limpia EXIT

export LD_LIBRARY_PATH="$ESTUDIO_LIBJACK"
export XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$XDG_RUNTIME_DIR"
export PIPEWIRE_REMOTE="$tmp/sin-pipewire"
export JACK_NO_START_SERVER=1
export JACK_DEFAULT_SERVER="estudio-prueba-$$"

jackd --no-realtime --name "$JACK_DEFAULT_SERVER" -d dummy -r 48000 -p 1024 >"$tmp/jackd.log" 2>&1 &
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
grep -q "not installed" "$tmp/superdirt.log" && fallos+=("falta un UGen (not installed)")
grep -qi "instrument not found" "$tmp/superdirt.log" && fallos+=("falta un instrumento")
grep -q "FAILURE IN SERVER" "$tmp/superdirt.log" && fallos+=("scsynth ha fallado (FAILURE IN SERVER)")
[ -z "$cortado" ] || fallos+=("cortado: $cortado")
[ "$rc" -eq 0 ] || fallos+=("sclang ha salido con $rc")

grep -E "SuperDirt listo|estudio: comprobado|estudio: muestras|JackDriver|not installed|FAILURE|ERROR" "$tmp/superdirt.log"
if [ "${#fallos[@]}" -gt 0 ]; then
  printf 'test: %s\n' "${fallos[@]}"
  echo "test: el registro entero:"
  cat "$tmp/superdirt.log"
  exit 1
fi
echo "test: el estudio arranca (SuperDirt, Dirt-Samples, sc3-plugins), sin sonar"

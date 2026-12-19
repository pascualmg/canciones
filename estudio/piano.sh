#!/usr/bin/env bash
# piano.sh: un piano virtual para tocar con el ratón o el teclado del ordenador. FluidSynth suena con un piano de
# cola (ESTUDIO_SOUNDFONT, YDP Grand) por PulseAudio (también PipeWire, con pipewire-pulse) y VMPK, el teclado en
# pantalla, se le conecta por ALSA. Cierra VMPK y se para todo.
set -euo pipefail
: "${ESTUDIO_SOUNDFONT:?se lanza desde nix develop (orden piano)}"
nombre="piano-estudio"
fluidsynth -a pulseaudio -m alsa_seq -o "midi.alsa_seq.id=$nombre" -s -i -g 1.0 "$ESTUDIO_SOUNDFONT" >/dev/null 2>&1 &
sinte=$!
trap 'kill "$sinte" 2>/dev/null' EXIT
vmpk &
teclado=$!
# Se conectan en cuanto los dos están en ALSA (unos segundos como mucho).
for _ in $(seq 50); do
  if aconnect -i | grep -q "VMPK Output" && aconnect -o | grep -q "$nombre"; then
    aconnect "VMPK Output" "$nombre" 2>/dev/null || true
    break
  fi
  sleep 0.2
done
wait "$teclado"

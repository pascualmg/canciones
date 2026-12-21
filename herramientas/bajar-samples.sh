#!/usr/bin/env bash
# Baja los instrumentos de verdad que no van a git (pesan) y los deja en samples/ con el nombre = nota MIDI,
# para tocarlos con `n` (cada fichero es una nota). Todos son de dominio público (CC0); el origen, en samples/README.org.
set -euo pipefail
cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)/samples"
midi() { local l=${1:0:1} a=0 o=${1: -1} b; [ "${1:1:1}" = "#" ] && a=1
  case $l in C) b=0;; D) b=2;; E) b=4;; F) b=5;; G) b=7;; A) b=9;; B) b=11;; esac; echo $(( (o+1)*12 + b + a )); }
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
# Guitarra de 7 cuerdas de Carbonthief (foro de Renoise, CC0): quintas, quintas apagadas con la palma y notas sueltas.
curl -sfL "https://files.renoise.com/forum/downloads/Instruments/Carbonthief-Seven_String_Guitar/Guitar%20by%20Carbonthief.xrni" -o "$t/g.zip"
(cd "$t" && unzip -q g.zip -d x)
for f in "$t"/x/SampleData/*.flac; do
  nm=$(basename "$f" .flac | sed -E 's/^Sample[0-9]+ \((.*)\)$/\1/'); nota=${nm%% *}; tipo=${nm#"$nota"}
  case "$tipo" in " Power Palm") d=gtr-palm;; " Power") d=gtr-quinta;; "") d=gtr-nota;; *) continue;; esac
  m=$(midi "$nota" 2>/dev/null) || continue; [ "$m" -gt 0 ] || continue
  mkdir -p "$d"; ffmpeg -nostdin -loglevel error -y -i "$f" -ar 48000 "$d/$(printf '%03d' "$m").wav"
done
# Cuerdas de VSCO 2 Community Edition (Versilian Studios, CC0).
B=https://raw.githubusercontent.com/sgossner/VSCO-2-CE/master
arbol=$(curl -s "https://api.github.com/repos/sgossner/VSCO-2-CE/git/trees/master?recursive=1")
vsco() { mkdir -p "$1"; jq -r --arg p "$2/" '.tree[]|select(.type=="blob")|.path|select(startswith($p))' <<<"$arbol" | grep -E "$3" |
  while read -r p; do n=$(basename "$p" | grep -oE '_[A-G]#?[0-9]_' | head -1 | tr -d _) || continue
    curl -sfL "$B/$(sed 's/ /%20/g; s/#/%23/g' <<<"$p")" -o "$1/$(printf '%03d' "$(midi "$n")").wav"; done; }
vsco vsco-violines "Strings/Violin Section/susVib" '_v2\.wav'
vsco vsco-chelos "Strings/Cello Section/susvib" '_v3_1\.wav'
# Batería acústica «Acoustic Kit Two Handed» de crash_noise_division (foro de Renoise, CC0): bat-kick-stop, bat-snare-center-l…
curl -sfL "https://files.renoise.com/forum/downloads/Instruments/Crash_noise_division-Acoustic_Kit_Two_Handed/AcousticKitTwoHanded.xrni" -o "$t/k.zip"
(cd "$t" && unzip -q k.zip -d k)
for f in "$t"/k/SampleData/*.flac; do nm=$(basename "$f" .flac | sed -E "s/^Sample[0-9]+ \\((.*)\\)$/\\1/"); g=$(sed -E "s/ [0-9]+$//; s/ /-/g" <<<"$nm"); v=${nm##* }
  mkdir -p "bat-$g"; ffmpeg -nostdin -loglevel error -y -i "$f" -ar 48000 "bat-$g/$v.wav"; done
for d in gtr-* vsco-* bat-*; do echo "$d: $(ls "$d" | wc -l) notas"; done
echo "Reinicia superdirt para que las cargue."

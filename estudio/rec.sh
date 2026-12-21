#!/usr/bin/env bash
# rec.sh FICHERO.wav: graba la salida del estudio (lo que sale del rack: SuperDirt y las capas de Surge XT ya
# mezclados, tras el EQ y el limitador) en estéreo, hasta Ctrl+C. Es «nix run .#rec -- FICHERO.wav».
#
# Graba de los puertos de JACK, nunca del monitor de los altavoces: la salida por defecto puede llevar su propio EQ y
# limitador (los de unos altavoces) y el gestor de sesión puede enchufarle al grabador el micro. Sin el rack, graba la
# salida de SuperDirt (out_1 y out_2). ESTUDIO_REC_PUERTOS (dos puertos separados por coma) graba de otros.
#
# Lo que vigila: antes de grabar, que los dos puertos no sean de una entrada de captura (micro, línea); mientras graba
# (los primeros ESTUDIO_REC_VIGILA segundos, 5 por defecto), que al grabador no le llegue nada más que esos dos puertos:
# si le llega otra cosa, para, borra el fichero y sale con 1. Al acabar, que L y R tengan señal (estéreo de verdad).
set -uo pipefail
# Nada lee de la entrada: lanzado desde un «ssh host bash -s <<EOF», ffmpeg (y otros hijos) se comerían el resto del
# guion que viene detrás.
exec </dev/null
[ $# -eq 1 ] && [ -n "$1" ] || { echo "uso: nix run .#rec -- FICHERO.wav (Ctrl+C para parar)" >&2; exit 2; }
fichero=$1
conjack() { if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then pw-jack "$@"; else "$@"; fi; }
# Los puertos por su nombre de PipeWire (pw-link) con PipeWire, o de JACK con un JACK de verdad: son los mismos para
# los clientes de JACK (SuperCollider, el rack), no para los nodos de PipeWire (que en JACK llevan delante la app).
if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then
  puertos=$(pw-link -o 2>/dev/null || true)
else
  puertos=$(jack_lsp 2>/dev/null || true)
fi
# Los del plato (estudio/plato.sh): con ESTUDIO_PLATO=b, limitador-b y SuperCollider-b.
lim="limitador${ESTUDIO_SUFIJO:-}" sc="${ESTUDIO_SC_JACK:-SuperCollider}"
if [ -n "${ESTUDIO_REC_PUERTOS:-}" ]; then
  izq=${ESTUDIO_REC_PUERTOS%%,*} der=${ESTUDIO_REC_PUERTOS##*,}
  [ "$izq,$der" = "$ESTUDIO_REC_PUERTOS" ] || { echo "rec: ESTUDIO_REC_PUERTOS son dos puertos («L,R»)" >&2; exit 2; }
elif grep -qxF "$lim:Output L" <<< "$puertos"; then
  izq="$lim:Output L" der="$lim:Output R"
elif grep -qxF "$sc:out_1" <<< "$puertos"; then
  izq="$sc:out_1" der="$sc:out_2"
else
  echo "rec: no hay estudio que grabar (ni el rack ni SuperDirt en JACK): nix run .#dev" >&2
  exit 1
fi

# Un puerto de captura es físico (la tarjeta: micro, línea) o es de un nodo de entrada de PipeWire.
de_captura() {
  local p=$1
  conjack jack_lsp -p "$p" 2>/dev/null | grep -q "physical" && return 0
  grep -Eqi "(capture|mic|input|source)[^:]*:|:(capture|mic)" <<< "$p" && ! grep -q "^SuperCollider:\|^limitador:" <<< "$p"
}
# Lo que se graba: la salida (L y R) y, con ESTUDIO_REC_PISTAS=1, detrás, una pareja por pista (stems): cada capa de
# Surge XT tras su compresor (comp-CAPA), las capas GM (gm), la sala, el bombo (la orbit 1 de SuperDirt, out_3 y
# out_4) y el resto de SuperDirt (out_1 y out_2); las que no están en el grafo, no. Las pistas van antes del EQ y del
# limitador: sumadas no dan la salida. Sus nombres, en orden, en FICHERO.pistas.
graba=("$izq" "$der")
if [ -n "${ESTUDIO_REC_PISTAS:-}" ]; then
  : "${ESTUDIO_INSTRUMENTOS:?se lanza con nix run .#grabar}"
  instrumentos=instrumentos; [ -f "$instrumentos" ] || instrumentos=$ESTUDIO_INSTRUMENTOS
  s=${ESTUDIO_SUFIJO:-}
  : >"$fichero.pistas"
  while IFS=$'\t' read -r nombre l r; do
    { grep -qxF "$l" <<< "$puertos" && grep -qxF "$r" <<< "$puertos"; } || continue
    graba+=("$l" "$r"); echo "$nombre" >>"$fichero.pistas"
  done < <(
    awk '$1 == "capa" { print $2 }' "$instrumentos" | while read -r c; do printf '%s\t%s\t%s\n' "$c" "comp-$c$s:Output L" "comp-$c$s:Output R"; done
    printf '%s\t%s\t%s\n' gm "gm$s:left" "gm$s:right" sala "sala$s:Audio Output 1" "sala$s:Audio Output 2" \
      bombo "$sc:out_3" "$sc:out_4" superdirt "$sc:out_1" "$sc:out_2")
fi
pistas_dice() {
  [ "${#graba[@]}" -gt 2 ] || return 0
  printf ' y %d pistas detrás (%s)' $(( ${#graba[@]} / 2 - 1 )) "$(paste -sd, "$fichero.pistas" | sed 's/,/, /g')"
}
for p in "${graba[@]}"; do
  grep -qxF "$p" <<< "$puertos" || { echo "rec: el puerto «$p» no existe" >&2; exit 1; }
  if de_captura "$p"; then
    echo "rec: «$p» es una entrada de captura (micro o línea): no la grabo" >&2
    exit 1
  fi
done

# El grabador. Con PipeWire (lo normal), pw-record sin enlazar (--target 0) y enlazado a mano a los dos puertos con
# pw-link: jack_rec con pw-jack se queda en silencio a los pocos segundos, y pw-record con --target a un nodo que no es
# una fuente se va al micro. Con un JACK de verdad (la prueba), jack_rec, que se llama jackrec.
nodo="estudio-rec-$$"
if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then
  llega() {
    pw-link -l 2>/dev/null | awk -v n="$nodo:" '
      /^[^ \t]/ { puerto = $0; next }
      index(puerto, n) == 1 && /\|<-/ { sub(/^[ \t]*\|<- /, ""); print }'
  }
  echo "rec: grabando «$izq» y «$der» en $fichero$(pistas_dice) (Ctrl+C para parar)" >&2
  # Estéreo, FL y FR; con pistas, AUX0, AUX1… (un canal por puerto, en el orden de «graba»).
  canales=(FL FR)
  if [ "${#graba[@]}" -gt 2 ]; then canales=(); for i in "${!graba[@]}"; do canales+=("AUX$i"); done; fi
  # A 96 kHz y 24 bits (ESTUDIO_REC_TASA; si no, ESTUDIO_TASA, la del motor): la del estudio. Si el audio va a otra
  # (superdirt lo avisa al arrancar), PipeWire la convierte: el fichero sale igual a la que se pide.
  tasa=${ESTUDIO_REC_TASA:-${ESTUDIO_TASA:-96000}}; [ "$tasa" != 0 ] || tasa=96000
  pw-record --target 0 -P "{ node.name = \"$nodo\" media.role = \"Production\" }" --channels "${#graba[@]}" \
    --channel-map "$(IFS=,; echo "${canales[*]}")" --rate "$tasa" --format s24 "$fichero" &
  grabador=$!
  for _ in $(seq 50); do pw-link -i 2>/dev/null | grep -qxF "$nodo:input_${canales[-1]}" && break; sleep 0.1; done
  for i in "${!graba[@]}"; do
    pw-link "${graba[$i]}" "$nodo:input_${canales[$i]}" && continue
    kill -INT "$grabador" 2>/dev/null; wait "$grabador" 2>/dev/null; rm -f "$fichero"
    echo "rec: no puedo enlazar el grabador a «${graba[$i]}»" >&2; exit 1
  done
else
  llega() {
    jack_lsp -c 2>/dev/null | awk '
      /^[^ \t]/ { puerto = $0; next }
      { sub(/^[ \t]+/, "") }
      puerto ~ /^jackrec[^:]*:input/ { print }'
  }
  echo "rec: grabando «$izq» y «$der» en $fichero$(pistas_dice) (Ctrl+C para parar)" >&2
  jack_rec -f "$fichero" -d 86400 -b 24 "${graba[@]}" &
  grabador=$!
fi
# El grabador puede quedarse colgado al cerrar desde su manejador de señales: si en 2 s no ha salido, se le mata (la
# cabecera se arregla después igual).
para() {
  kill -INT "$grabador" 2>/dev/null
  for _ in $(seq 20); do kill -0 "$grabador" 2>/dev/null || return 0; sleep 0.1; done
  kill -KILL "$grabador" 2>/dev/null
}
trap para INT TERM
fin=$((SECONDS + ${ESTUDIO_REC_VIGILA:-5}))
while [ $SECONDS -lt $fin ] && kill -0 "$grabador" 2>/dev/null; do
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    if ! grep -qxF -- "$p" <<< "$(printf '%s\n' "${graba[@]}")"; then
      para; wait "$grabador" 2>/dev/null
      rm -f "$fichero"
      echo "rec: al grabador le llega «$p», que no es la salida del estudio (¿el micro?): paro y borro $fichero" >&2
      exit 1
    fi
  done < <(llega)
  sleep 0.2
done
wait "$grabador"; while kill -0 "$grabador" 2>/dev/null; do wait "$grabador"; done
trap - INT TERM
# jack_rec sale por la señal sin cerrar la cabecera del WAV: se arreglan los dos tamaños (RIFF y data). El trozo
# «data» está en el byte 36 en la cabecera canónica (estéreo) y más adelante en la de muchos canales (WAVE_FORMAT_
# EXTENSIBLE, con las pistas): se busca en los primeros 256 bytes (la de pw-record ya sale cerrada: no cambia).
le32() { local n=$1; printf '%b' "$(printf '\\0%03o\\0%03o\\0%03o\\0%03o' $((n & 255)) $((n >> 8 & 255)) $((n >> 16 & 255)) $((n >> 24 & 255)))"; }
[ -s "$fichero" ] || { echo "rec: no se ha grabado nada" >&2; exit 1; }
datos_en=$(head -c 256 "$fichero" | grep -abo data | head -1 | cut -d: -f1)
if [ -n "$datos_en" ]; then
  tam=$(stat -c %s "$fichero")
  le32 $((tam - 8)) | dd of="$fichero" bs=1 seek=4 conv=notrunc status=none
  le32 $((tam - datos_en - 8)) | dd of="$fichero" bs=1 seek=$((datos_en + 4)) conv=notrunc status=none
fi

pico() { sox "$fichero" -n remix "$1" stat 2>&1 | awk '/Maximum amplitude/ { print $3 }'; }
l=$(pico 1) r=$(pico 2)
if awk -v l="${l:-0}" -v r="${r:-0}" 'BEGIN { exit !((l > 0.0001) != (r > 0.0001)) }'; then
  echo "rec: $fichero NO es estéreo: L pico ${l:-0}, R pico ${r:-0} (un canal mudo)" >&2
  exit 3
fi
echo "rec: $fichero grabado en estéreo (L pico $l, R pico $r)" >&2

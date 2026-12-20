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
for p in "$izq" "$der"; do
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
  echo "rec: grabando «$izq» y «$der» en $fichero (Ctrl+C para parar)" >&2
  pw-record --target 0 -P "{ node.name = \"$nodo\" media.role = \"Production\" }" --channels 2 --format s24 \
    "$fichero" &
  grabador=$!
  for _ in $(seq 50); do pw-link -i 2>/dev/null | grep -qxF "$nodo:input_FR" && break; sleep 0.1; done
  if ! pw-link "$izq" "$nodo:input_FL" || ! pw-link "$der" "$nodo:input_FR"; then
    kill -INT "$grabador" 2>/dev/null; wait "$grabador" 2>/dev/null; rm -f "$fichero"
    echo "rec: no puedo enlazar el grabador a «$izq» y «$der»" >&2; exit 1
  fi
else
  llega() {
    jack_lsp -c 2>/dev/null | awk '
      /^[^ \t]/ { puerto = $0; next }
      { sub(/^[ \t]+/, "") }
      puerto ~ /^jackrec[^:]*:input/ { print }'
  }
  echo "rec: grabando «$izq» y «$der» en $fichero (Ctrl+C para parar)" >&2
  jack_rec -f "$fichero" -d 86400 -b 24 "$izq" "$der" &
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
    if [ "$p" != "$izq" ] && [ "$p" != "$der" ]; then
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

# jack_rec sale por la señal sin cerrar la cabecera del WAV: se arreglan los dos tamaños (RIFF y data), si la
# cabecera es la canónica de 44 bytes (la de pw-record ya sale cerrada).
le32() { local n=$1; printf '%b' "$(printf '\\0%03o\\0%03o\\0%03o\\0%03o' $((n & 255)) $((n >> 8 & 255)) $((n >> 16 & 255)) $((n >> 24 & 255)))"; }
[ -s "$fichero" ] || { echo "rec: no se ha grabado nada" >&2; exit 1; }
if [ "$(dd if="$fichero" bs=1 skip=36 count=4 status=none)" = data ]; then
  tam=$(stat -c %s "$fichero")
  le32 $((tam - 8)) | dd of="$fichero" bs=1 seek=4 conv=notrunc status=none
  le32 $((tam - 44)) | dd of="$fichero" bs=1 seek=40 conv=notrunc status=none
fi

pico() { sox "$fichero" -n remix "$1" stat 2>&1 | awk '/Maximum amplitude/ { print $3 }'; }
l=$(pico 1) r=$(pico 2)
if awk -v l="${l:-0}" -v r="${r:-0}" 'BEGIN { exit !((l > 0.0001) != (r > 0.0001)) }'; then
  echo "rec: $fichero NO es estéreo: L pico ${l:-0}, R pico ${r:-0} (un canal mudo)" >&2
  exit 3
fi
echo "rec: $fichero grabado en estéreo (L pico $l, R pico $r)" >&2

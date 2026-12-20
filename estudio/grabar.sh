#!/usr/bin/env bash
# grabar.sh CANCIÓN.tidal [-o SALIDA.ogg] [--cola S] [--pistas]: la canción de punta a punta, en un ogg masterizado. Es
# «nix run .#grabar -- CANCIÓN.tidal», con el estudio levantado (nix run .#dev).
#
#   1. graba la salida del estudio (.#rec: el limitador, en estéreo, nunca el micro) en .data/grabar/NOMBRE-bruto.wav;
#   2. toca la canción (.#tocar) y pone el ciclo a 0 (resetCycles): el compás 0 es el primero de la cabecera;
#   3. para sola tras el último compás («-- N compases» de la cabecera, o el final de la última sección): manda «hush»,
#      deja sonar la cola (--cola, 4 s por defecto: la sala y los ecos) y para de grabar. El compás que suena lo dice
#      SuperDirt (ESTUDIO_COMPAS, como el pane del compás);
#   4. quita el silencio del principio, masteriza a -14 LUFS integrados con el pico real a -1 dBTP (loudnorm de ffmpeg,
#      en dos pasadas y lineal) y lo guarda en ogg (Vorbis), por defecto .data/grabar/NOMBRE.ogg;
#   5. dice cómo ha quedado: la sonoridad y el pico real del ogg, y el nivel de L, de R y de L-R (lo que no está en el
#      centro: el estéreo de verdad).
#   6. con --pistas, además, una pista por capa (stems; .#rec con ESTUDIO_REC_PISTAS: cada capa de Surge XT tras su
#      compresor, las GM, la sala, el bombo y el resto de SuperDirt), grabadas a la vez que la salida, en WAV de 24 bits
#      sin masterizar y recortadas igual que ella: en .data/grabar/NOMBRE-pistas/PISTA.wav.
#
# Ctrl+C para la canción y la grabación (y no masteriza). Sale con 1 si algo falla o si el ogg no llega a lo pedido.
# ESTUDIO_GRABAR_TOCA: otra orden para empezar a tocar (recibe la canción; la usa .#test); ESTUDIO_GRABAR_TRAZA=1:
# traza la espera del último compás (set -x). Nix pone ESTUDIO_REC,
# ESTUDIO_TOCAR, ESTUDIO_COMPAS_BIN y ESTUDIO_CABECERA.
set -uo pipefail
# Nada lee de la entrada: lanzado desde un «ssh host bash -s <<EOF», ffmpeg (y otros hijos) se comerían el resto del
# guion que viene detrás.
exec </dev/null
: "${ESTUDIO_REC:?se lanza con nix run .#grabar}" "${ESTUDIO_TOCAR:?se lanza con nix run .#grabar}"
: "${ESTUDIO_COMPAS_BIN:?se lanza con nix run .#grabar}" "${ESTUDIO_CABECERA:?se lanza con nix run .#grabar}"

uso() { echo "uso: nix run .#grabar -- CANCIÓN.tidal [-o SALIDA.ogg] [--cola SEGUNDOS] [--pistas]" >&2; exit 2; }
cancion="" salida="" cola=4 lufs=-14 tp=-1 pistas=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) shift; salida=${1:-} ;;
    --cola) shift; cola=${1:-} ;;
    --pistas) pistas=1 ;;
    -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) uso ;;
    *) cancion=$1 ;;
  esac
  shift
done
[ -n "$cancion" ] || uso
[ -f "$cancion" ] || { echo "grabar: la canción «$cancion» no existe" >&2; exit 2; }
[[ $cola =~ ^[0-9]+([.][0-9]+)?$ ]] || { echo "grabar: --cola son segundos («$cola»)" >&2; exit 2; }

raiz=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
datos="${ESTUDIO_DATA:-$raiz/.data}/grabar"
mkdir -p "$datos"
total=$(awk -f "$ESTUDIO_CABECERA" "$cancion" | awk '$1 == "total" { print $2 }')
[ -n "$total" ] && [ "$total" -gt 0 ] || {
  echo "grabar: la cabecera de $cancion no dice cuántos compases tiene («-- N compases» o las secciones «-- A-B NOMBRE»)" >&2
  exit 2
}
nombre=$(basename "$cancion" .tidal)
salida=${salida:-$datos/$nombre.ogg}
bruto="$datos/$nombre-bruto.wav"
compas="${ESTUDIO_COMPAS:-${ESTUDIO_DATA:-$raiz/.data}/compas}"
export ESTUDIO_COMPAS="$compas"
rm -f "$compas" "$bruto" "$datos/$nombre-todo.wav" "$datos/$nombre-todo.wav.pistas"

rec="" toca=""
para() {
  "$ESTUDIO_TOCAR" --parar >/dev/null 2>&1
  [ -z "$toca" ] || kill -- "-$toca" 2>/dev/null
  if [ -n "$rec" ]; then kill -INT -- "-$rec" 2>/dev/null; wait "$rec"; fi
}
trap 'echo "grabar: cortado: paro la canción y la grabación (sin masterizar)" >&2; para; exit 1' INT TERM

# 1. Grabar.
# Con --pistas, la salida y las pistas en un solo WAV de muchos canales (a la vez, sin desfase); luego se separan.
todo="$bruto"; [ -z "$pistas" ] || todo="$datos/$nombre-todo.wav"
setsid env ESTUDIO_REC_PISTAS="$pistas" "$ESTUDIO_REC" "$todo" >"$datos/rec.log" 2>&1 &
rec=$!
for _ in $(seq 100); do grep -q "rec: grabando" "$datos/rec.log" 2>/dev/null && break; kill -0 "$rec" 2>/dev/null || break; sleep 0.1; done
if ! grep -q "rec: grabando" "$datos/rec.log" 2>/dev/null; then
  echo "grabar: no se puede grabar:" >&2; cat "$datos/rec.log" >&2; rec=""; para; exit 1
fi
echo "grabar: grabando en $bruto; toco $cancion ($total compases)" >&2

# 2. Tocar desde el compás 0.
if [ -n "${ESTUDIO_GRABAR_TOCA:-}" ]; then
  setsid bash -c "$ESTUDIO_GRABAR_TOCA" _ "$cancion" >"$datos/toca.log" 2>&1 &
  toca=$!
else
  "$ESTUDIO_TOCAR" "$cancion" || { para; exit 1; }
  echo resetCycles >>"${ESTUDIO_TIDAL_IN:-${ESTUDIO_DATA:-$raiz/.data}/tidal.in}"
fi

# 3. Hasta el último compás (compas.sh hasta: con el último compás que ha sonado y su hora, cuándo acaba el último).
[ -z "${ESTUDIO_GRABAR_TRAZA:-}" ] || set -x
if ! ESTUDIO_COMPAS_ESPERA="${ESTUDIO_GRABAR_ESPERA:-30}" "$ESTUDIO_COMPAS_BIN" hasta "$total"; then
  echo "grabar: no suena nada (en ${ESTUDIO_GRABAR_ESPERA:-30} s, ni un compás): ¿está levantado nix run .#dev?" >&2
  para; exit 1
fi
"$ESTUDIO_TOCAR" --parar >/dev/null 2>&1
[ -z "$toca" ] || kill -- "-$toca" 2>/dev/null
echo "grabar: compás $total: hush; la cola, $cola s" >&2
sleep "$cola"
kill -INT -- "-$rec" 2>/dev/null
wait "$rec"; rc=$?
rec=""
cat "$datos/rec.log" >&2
[ "$rc" -eq 0 ] || { echo "grabar: la grabación ha fallado (sale con $rc)" >&2; exit 1; }
[ -z "$pistas" ] || sox "$todo" "$bruto" remix 1 2 || exit 1

# 4. Recortar el silencio del principio, masterizar y a ogg.
recortado="$datos/$nombre-recortado.wav"
sox "$bruto" "$recortado" silence 1 0.01 0.05% || exit 1
antes=$(soxi -D "$bruto") despues=$(soxi -D "$recortado")
echo "grabar: quito $(awk -v a="$antes" -v d="$despues" 'BEGIN { printf "%.2f", a - d }') s de silencio del principio" >&2
# 6. Las pistas (--pistas): cada pareja de canales tras la salida, con lo mismo quitado del principio.
if [ -n "$pistas" ]; then
  dir="$datos/$nombre-pistas"
  rm -rf "$dir"; mkdir -p "$dir"
  quitado=$(awk -v a="$antes" -v d="$despues" 'BEGIN { printf "%.6f", a - d }')
  i=3
  while read -r pista; do
    sox "$todo" -b 24 "$dir/$pista.wav" remix "$i" $((i + 1)) trim "$quitado" || exit 1
    echo "grabar: pista $pista: $dir/$pista.wav (pico $(sox "$dir/$pista.wav" -n stat 2>&1 | awk '/Maximum amplitude/ { print $3 }'))" >&2
    i=$((i + 2))
  done <"$todo.pistas"
  [ "$i" -gt 3 ] || echo "grabar: --pistas: no había ninguna pista que grabar (¿está el rack?)" >&2
fi
medida=$(ffmpeg -nostdin -hide_banner -nostats -i "$recortado" -af "loudnorm=I=$lufs:TP=$tp:LRA=11:print_format=json" \
  -f null - 2>&1 | sed -n '/^{/,/^}/p')
m() { jq -r ".$1" <<< "$medida"; }
[ -n "$(m input_i)" ] && [ "$(m input_i)" != null ] || { echo "grabar: no he podido medir la sonoridad" >&2; exit 1; }
filtro="loudnorm=I=$lufs:TP=$tp:LRA=11:measured_I=$(m input_i):measured_TP=$(m input_tp)"
filtro+=":measured_LRA=$(m input_lra):measured_thresh=$(m input_thresh):offset=$(m target_offset):linear=true"
mkdir -p "$(dirname "$salida")"
ffmpeg -nostdin -hide_banner -nostats -loglevel error -y -i "$recortado" -af "$filtro" -ar 48000 -c:a libvorbis -q:a 6 \
  "$salida" || { echo "grabar: no he podido masterizar" >&2; exit 1; }

# 5. Cómo ha quedado.
resumen=$(ffmpeg -nostdin -hide_banner -nostats -i "$salida" -af ebur128=peak=true -f null - 2>&1 | sed -n '/Summary:/,$p')
i=$(awk '/^ *I:/ { print $2; exit }' <<< "$resumen")
pico=$(awk '/Peak:/ { print $2; exit }' <<< "$resumen")
plano="$datos/$nombre-final.wav"
ffmpeg -nostdin -hide_banner -loglevel error -y -i "$salida" "$plano" || exit 1
nivel() { sox "$plano" -n remix "$1" stats 2>&1 | awk '/RMS lev dB/ { r = $4 } /Pk lev dB/ { p = $4 } END { printf "RMS %s dB, pico %s dB", r, p }'; }
echo "grabar: $salida ($(awk -v d="$(soxi -D "$plano")" 'BEGIN { printf "%d:%02d", d / 60, d % 60 }'))"
echo "grabar: sonoridad $i LUFS integrados y pico real $pico dBTP (objetivo: $lufs LUFS y $tp dBTP)"
echo "grabar: L: $(nivel 1); R: $(nivel 2); L-R: $(nivel 1,2i)"
rm -f "$plano"
if awk -v i="$i" -v p="$pico" -v l="$lufs" -v t="$tp" 'BEGIN { exit !(i != "" && i - l <= 1 && l - i <= 1 && p <= t + 0.3) }'; then
  echo "grabar: masterizado"
else
  echo "grabar: el ogg NO llega a lo pedido ($lufs LUFS ±1 y $tp dBTP): revisa la mezcla"; exit 1
fi

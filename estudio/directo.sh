#!/usr/bin/env bash
# directo.sh [CANCIÓN] [--ensayo | --emitir] [--comprobar]: el directo en Twitch con OBS. Es «nix run .#directo», con
# el estudio levantado (nix run .#ide o .#dev).
#
#   directo [CANCIÓN]       OBS con la escena del directo, listo para emitir: el botón «Iniciar transmisión» lo
#                           pulsa quien emite
#   directo --emitir        lo mismo, y OBS empieza a emitir solo al abrirse (--startstreaming): para quien lo lanza a
#                           sabiendas
#   directo --ensayo        lo mismo, pero OBS empieza a grabar solo, en local (video/, en mkv) y sin emitir: para
#                           revisarlo antes
#   directo --comprobar     sin abrir nada: la escena es válida, sus fuentes existen en el OBS del flake, el audio
#                           sale solo del limitador y el vídeo solo de la pantalla del directo; y dice el perfil (la
#                           calidad) y el servicio que tendría OBS, sin enseñar la clave. Sale con 1 si algo falla
#
# La pantalla del directo es una pantalla X propia y sin nada más (Xvfb, 1920x1080): el editor con la canción en
# grande a la izquierda, projectM arriba a la derecha y cava debajo. OBS la captura entera, así que nunca sale el
# escritorio de quien emite (ni su barra, ni sus avisos). El audio, una fuente propia de PipeWire (ESTUDIO_DIRECTO_FUENTE,
# «estudio-directo») a la que solo se enchufan los dos puertos del limitador (o ESTUDIO_DIRECTO_PUERTOS, «izq,der»):
# si alguien le enchufa otra cosa, se desenchufa. Ni micro ni escritorio: OBS no tiene más fuentes de audio. projectM y
# cava escuchan esa misma fuente (a projectM, un bucle le quita cualquier otro cable: PipeWire le enchufaba el micro);
# projectM, con los presets del flake, en orden aleatorio y uno cada ESTUDIO_DIRECTO_PRESET_S segundos (20).
#
# El subtítulo: abajo, en grande, la cabecera del último cambio (la línea «-- ═══ TÍTULO ═══», su explicación en
# comentarios y una línea «--» que la cierra) de .data/jam-cambio.tidal (ESTUDIO_DIRECTO_SUBTITULO_DE, otro fichero).
# Cada segundo, si el fichero ha cambiado, se saca a .data/subtitulo.txt (estudio/subtitulo.awk, sin los «--») y OBS
# lo lee de ahí (una fuente de texto, «Subtítulo»), sobre una franja oscura. Sin cabecera, sin subtítulo.
# «--subtitulo FICHERO» dice qué saldría. El chat de Twitch, a la derecha: su ventana aparte, de solo lectura y sin
# cuenta, del canal de ESTUDIO_TWITCH_CANAL o de ~/.config/estudio/twitch-canal (nunca en el repo); sin canal, sin chat.
#
# El escritorio en vez de la pantalla propia: ESTUDIO_DIRECTO_PANTALLA=:0 emite esa pantalla X (lo que se vea en ella,
# avisos incluidos: lo decide quien emite) y no abre ni coloca ventanas; ESTUDIO_DIRECTO_ZONA=X,Y,ANCHO,ALTO, solo esa
# parte (escalada a 1920x1080: mejor de 16:9, y sin las barras del escritorio).
#
# La calidad (ESTUDIO_DIRECTO_CALIDAD): 720p por defecto (escalada de la pantalla de 1080) a 3000 kbps, para que el
# sonido llegue aunque la conexión de quien lo ve vaya justa; 1080p a 6000 o 480p a 1500. Los bitrates, también
# sueltos: ESTUDIO_DIRECTO_VIDEO_KBPS y ESTUDIO_DIRECTO_AUDIO_KBPS (AAC, 160 por defecto). Keyframe cada 2 s.
#
# OBS, el del flake, con su configuración en .data/directo/obs (nunca la de ~/.config/obs-studio): el perfil
# «Estudio» y las escenas, de estudio/directo/escenas.json cada vez que se abre. El codificador, NVENC si la máquina lo
# tiene (si no, x264; ESTUDIO_DIRECTO_CODIFICADOR lo fuerza). La clave de Twitch nunca va en el repo. Tres maneras, en
# este orden: ESTUDIO_TWITCH_SERVICIO=RUTA, el service.json del OBS de quien emite (por ejemplo
# ~/.config/obs-studio/basic/profiles/SU-PERFIL/service.json), que se enlaza sin leerlo ni copiarlo (si OBS guarda
# encima del enlace, esa copia se borra al cerrar); un fichero de una línea con permisos 0600, por defecto
# ~/.config/estudio/twitch-clave (ESTUDIO_TWITCH_CLAVE, otra ruta); o escribirla en OBS (Ajustes > Emisión; se queda en
# .data/directo, fuera de git, con 0600). Este guion nunca la enseña.
#
# Nix pone ESTUDIO_OBS, ESTUDIO_OBS_PLUGINS, ESTUDIO_OBS_VERSION, ESTUDIO_ESCENAS, ESTUDIO_EDITOR, ESTUDIO_CAVA_CONF,
# ESTUDIO_PROJECTM_PRESETS, ESTUDIO_SUBTITULO_AWK y el PATH (Xvfb, xterm, xdotool, projectMSDL, cava, pw-loopback,
# pw-link, pactl, jq).
set -uo pipefail
# Nada lee de la entrada: lanzado desde un «ssh host bash -s <<EOF», ffmpeg (y otros hijos) se comerían el resto del
# guion que viene detrás.
exec </dev/null
: "${ESTUDIO_OBS:?se lanza con nix run .#directo}" "${ESTUDIO_OBS_PLUGINS:?se lanza con nix run .#directo}"
: "${ESTUDIO_ESCENAS:?se lanza con nix run .#directo}" "${ESTUDIO_EDITOR:?se lanza con nix run .#directo}"
: "${ESTUDIO_CAVA_CONF:?se lanza con nix run .#directo}" "${ESTUDIO_OBS_VERSION:?se lanza con nix run .#directo}"

uso() { echo "uso: nix run .#directo -- [CANCIÓN.tidal] [--ensayo | --emitir] [--comprobar]" >&2; exit 2; }
raiz=$PWD
datos="${ESTUDIO_DATA:-$raiz/.data}/directo"
obsdir="$datos/obs/obs-studio"
fuente="${ESTUDIO_DIRECTO_FUENTE:-estudio-directo${ESTUDIO_SUFIJO:-}}" descripcion="Estudio: directo (el limitador${ESTUDIO_SUFIJO:-})"
clave="${ESTUDIO_TWITCH_CLAVE:-${XDG_CONFIG_HOME:-$HOME/.config}/estudio/twitch-clave}"
servicio="${ESTUDIO_TWITCH_SERVICIO:-}"
escenas="${ESTUDIO_DIRECTO_ESCENAS:-$ESTUDIO_ESCENAS}"
subtitulo_de="${ESTUDIO_DIRECTO_SUBTITULO_DE:-${ESTUDIO_DATA:-$raiz/.data}/jam-cambio.tidal}"
subtitulo="${ESTUDIO_DATA:-$raiz/.data}/subtitulo.txt"
ancho=1920 alto=1080
# projectM: los presets del flake (ESTUDIO_PROJECTM_PRESETS; projectMSDL no trae ninguno y, sin ellos, solo enseña el
# logo), en orden aleatorio, uno cada ESTUDIO_DIRECTO_PRESET_S segundos (20) con 3 s de transición. Uno por línea.
preset_s="${ESTUDIO_DIRECTO_PRESET_S:-20}"
argumentos_projectm() {
  printf '%s\n' -d "$descripcion" --width 640 --height 540 "--presetPath=${ESTUDIO_PROJECTM_PRESETS:-}" \
    --shuffleEnabled=1 "--presetDuration=$preset_s" --transitionDuration=3
}

# Los cables de projectM, por la lista de «pw-link -l» (en la entrada): solo la fuente del directo. Con -d, SDL no
# siempre engancha esa fuente y PipeWire le enchufa el micro por defecto (--plan-projectm FICHERO: el de ese fichero,
# para las pruebas). Saca el plan, «+» o «-», origen y destino
# separados por tabuladores: a sus entradas (NODO:input_*, ESTUDIO_DIRECTO_PROJECTM, por defecto projectMSDL) llega
# FUENTE:capture_FL a la FL, FR a la FR, y las dos a una MONO; cualquier otra cosa, fuera.
plan_projectm() {
  awk -v nodo="${ESTUDIO_DIRECTO_PROJECTM:-projectMSDL}" -v f="$fuente" '
    /^[^ \t]/ { p = $0; if (index(p, nodo ":input_") == 1) puertos[p] = 1; next }
    /\|<-/ { o = $0; sub(/^[ \t]*\|<-[ \t]*/, "", o); if (index(p, nodo ":input_") == 1) hay[o "\t" p] = 1 }
    END {
      for (p in puertos) {
        n = 0
        if (p ~ /_FL$/) quiero[++n] = f ":capture_FL"
        else if (p ~ /_FR$/) quiero[++n] = f ":capture_FR"
        else { quiero[++n] = f ":capture_FL"; quiero[++n] = f ":capture_FR" }
        for (i = 1; i <= n; i++) { bueno[quiero[i] "\t" p] = 1; if (!((quiero[i] "\t" p) in hay)) print "+\t" quiero[i] "\t" p }
      }
      for (k in hay) if (!(k in bueno)) print "-\t" k
    }'
}

ensayo="" emitir="" comprobar="" cancion=""
while [ $# -gt 0 ]; do
  case "$1" in
    --ensayo) ensayo=si ;;
    --emitir) emitir=si ;;
    --comprobar) comprobar=si ;;
    --plan-projectm) plan_projectm < "${2:?uso: --plan-projectm FICHERO (la salida de pw-link -l)}"; exit 0 ;;
    --subtitulo) awk -f "${ESTUDIO_SUBTITULO_AWK:?se lanza con nix run .#directo}" "${2:?uso: --subtitulo FICHERO}"; exit ;;
    -h | --help) sed -n '2,49p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) uso ;;
    *) cancion=$1 ;;
  esac
  shift
done
[ -n "$cancion" ] || { [ -f "${ESTUDIO_DATA:-$raiz/.data}/cancion" ] && cancion=$(cat "${ESTUDIO_DATA:-$raiz/.data}/cancion"); }
if [ -n "$ensayo" ] && [ -n "$emitir" ]; then echo "directo: --ensayo no emite y --emitir sí: uno u otro" >&2; exit 2; fi
case $preset_s in ''|*[!0-9]*|0) echo "directo: ESTUDIO_DIRECTO_PRESET_S tiene que ser un número de segundos (no «$preset_s»)" >&2; exit 2 ;; esac

# La calidad de la emisión (ESTUDIO_DIRECTO_CALIDAD): la pantalla del directo es de 1080 y OBS la escala. Por defecto
# 720p a 3000 kbps (que el sonido llegue aunque la conexión de quien lo ve vaya justa); el audio, AAC a 160 kbps. Los
# bitrates, también sueltos: ESTUDIO_DIRECTO_VIDEO_KBPS y ESTUDIO_DIRECTO_AUDIO_KBPS. El keyframe, cada 2 s: lo pone
# OBS con el servicio de Twitch (su recomendado).
calidad="${ESTUDIO_DIRECTO_CALIDAD:-720p}"
case "$calidad" in
  1080p) salida_ancho=1920 salida_alto=1080 video_kbps=6000 ;;
  720p) salida_ancho=1280 salida_alto=720 video_kbps=3000 ;;
  480p) salida_ancho=854 salida_alto=480 video_kbps=1500 ;;
  *) echo "directo: ESTUDIO_DIRECTO_CALIDAD=$calidad no existe (1080p, 720p o 480p)" >&2; exit 2 ;;
esac
video_kbps="${ESTUDIO_DIRECTO_VIDEO_KBPS:-$video_kbps}" audio_kbps="${ESTUDIO_DIRECTO_AUDIO_KBPS:-160}"
case "$video_kbps$audio_kbps" in *[!0-9]*) echo "directo: los kbps van en números" >&2; exit 2 ;; esac

# El codificador de OBS (modo sencillo): NVENC si el ayudante de OBS (obs-nvenc-test, con la ruta del driver) dice que
# la máquina lo tiene; si no, x264.
codificador() {
  if [ -n "${ESTUDIO_DIRECTO_CODIFICADOR:-}" ]; then echo "$ESTUDIO_DIRECTO_CODIFICADOR"
  elif [ -d /run/opengl-driver/lib ] && LD_LIBRARY_PATH=/run/opengl-driver/lib timeout 20 "$ESTUDIO_OBS_PLUGINS/../../bin/obs-nvenc-test" 2>/dev/null |
      grep -qx "nvenc_supported=true"; then
    echo nvenc
  else echo x264; fi
}

# Las escenas para la pantalla PANTALLA (":N"): la plantilla con la pantalla y la fuente de audio puestas.
#   Con una zona (ESTUDIO_DIRECTO_ZONA, «X,Y,ANCHO,ALTO» de una pantalla de $2x$3), se emite solo esa parte, escalada
#   a la pantalla del directo; con el canal de Twitch (twitch_canal), su chat; sin canal, sin chat.
escenas_para() {
  local zona=${ESTUDIO_DIRECTO_ZONA:-} x=0 y=0 an=0 al=0 chat=""
  [ -z "$zona" ] || IFS=, read -r x y an al <<< "$zona"
  chat=$(twitch_canal) && chat="https://www.twitch.tv/popout/$chat/chat?popout="
  sed -e "s|@PANTALLA@|$1|g" -e "s|@FUENTE@|$fuente|g" -e "s|@SUBTITULO@|$subtitulo|g" -e "s|@CHAT@|$chat|g" \
    "$escenas" | jq --arg zona "$zona" --argjson x "$x" --argjson y "$y" --argjson an "$an" --argjson al "$al" \
      --argjson pan "${2:-0}" --argjson pal "${3:-0}" --arg chat "$chat" --argjson w "$ancho" --argjson h "$alto" '
    (if $zona == "" then . else
      (.sources[0].settings.items[] | select(.name == "Pantalla del directo")) |= (. + {
        crop_left: $x, crop_top: $y, crop_right: ($pan - $x - $an), crop_bottom: ($pal - $y - $al),
        bounds_type: 2, bounds_align: 0, bounds: { x: $w, y: $h } })
    end)
    | if $chat != "" then . else
        .sources |= map(select(.name != "Chat")) | .sources[0].settings.items |= map(select(.name != "Chat"))
      end'
}

# El canal de Twitch para el chat (solo lectura, sin cuenta): ESTUDIO_TWITCH_CANAL o la primera línea de
# ~/.config/estudio/twitch-canal (ESTUDIO_TWITCH_CANAL_FICHERO). Nunca va en el repo. Sin canal, sale con 1.
twitch_canal() {
  local c=${ESTUDIO_TWITCH_CANAL:-} f="${ESTUDIO_TWITCH_CANAL_FICHERO:-${XDG_CONFIG_HOME:-$HOME/.config}/estudio/twitch-canal}"
  [ -n "$c" ] || { [ -f "$f" ] && c=$(head -n 1 "$f" | tr -d '[:space:]'); }
  [[ $c =~ ^[A-Za-z0-9_]{3,25}$ ]] || return 1
  echo "$c"
}

# La zona del escritorio que se emite: «X,Y,ANCHO,ALTO» en números y dentro de la pantalla (ANCHO x ALTO de $1 y $2).
zona_valida() {
  local x y an al
  [ -n "${ESTUDIO_DIRECTO_ZONA:-}" ] || return 0
  [[ $ESTUDIO_DIRECTO_ZONA =~ ^[0-9]+,[0-9]+,[0-9]+,[0-9]+$ ]] || return 1
  IFS=, read -r x y an al <<< "$ESTUDIO_DIRECTO_ZONA"
  [ "$an" -gt 0 ] && [ "$al" -gt 0 ] && [ $((x + an)) -le "$1" ] && [ $((y + al)) -le "$2" ]
}

# El subtítulo: cada segundo, la cabecera del cambio (subtitulo_de) y, si es otra, a subtitulo (de una vez, con mv:
# OBS nunca lee uno a medias). Sin fichero o sin cabecera, vacío.
subtitulos() {
  while true; do
    { [ ! -f "$subtitulo_de" ] || awk -f "$ESTUDIO_SUBTITULO_AWK" "$subtitulo_de"; } > "$subtitulo.nuevo"
    if cmp -s "$subtitulo.nuevo" "$subtitulo"; then rm -f "$subtitulo.nuevo"
    else mv "$subtitulo.nuevo" "$subtitulo" && echo "directo: subtítulo: $(head -n 1 "$subtitulo")"; fi
    sleep 1
  done
}

# Que unas escenas valen para el directo: dice cada fuente y sale con 1 si algo falla. La pantalla esperada, $2.
comprueba_escenas() {
  local f=$1 pantalla=$2 mal=0 actual tipos id falta
  if ! jq -e . "$f" >/dev/null 2>&1; then echo "directo: las escenas no son JSON válido ($escenas)"; return 1; fi
  actual=$(jq -r '.current_scene // ""' "$f")
  if ! jq -e --arg e "$actual" '[.sources[] | select(.id == "scene" and .name == $e)] | length == 1' "$f" >/dev/null; then
    echo "directo: la escena actual «$actual» no está entre las escenas"; mal=1
  fi
  # Cada elemento de una escena, una fuente que existe.
  falta=$(jq -r '[.sources[].name] as $n | .sources[] | select(.id == "scene") | .settings.items[].name |
    select(. as $i | $n | index($i) | not)' "$f")
  [ -z "$falta" ] || { echo "directo: la escena nombra fuentes que no existen: $(tr '\n' ' ' <<< "$falta")"; mal=1; }
  # Cada tipo de fuente, del OBS del flake (su plugin lo trae); y solo estos: la escena, la pantalla, el audio, el
  # subtítulo, su franja y el chat.
  tipos=$(jq -r '.sources[].id' "$f" | sort -u)
  for id in $tipos; do
    case "$id" in
      scene) ;;
      xshm_input)
        if grep -qa xshm_input_v2 "$ESTUDIO_OBS_PLUGINS/linux-capture.so" 2>/dev/null; then
          echo "directo: fuente de vídeo xshm_input: la trae el OBS del flake (linux-capture)"
        else echo "directo: la fuente xshm_input no está en el OBS del flake"; mal=1; fi ;;
      pulse_input_capture)
        if grep -qa pulse_input_capture "$ESTUDIO_OBS_PLUGINS/linux-pulseaudio.so" 2>/dev/null; then
          echo "directo: fuente de audio pulse_input_capture: la trae el OBS del flake (linux-pulseaudio)"
        else echo "directo: la fuente pulse_input_capture no está en el OBS del flake"; mal=1; fi ;;
      text_ft2_source)
        if grep -qa text_ft2_source "$ESTUDIO_OBS_PLUGINS/text-freetype2.so" 2>/dev/null; then
          echo "directo: fuente de texto text_ft2_source: la trae el OBS del flake (text-freetype2)"
        else echo "directo: la fuente text_ft2_source no está en el OBS del flake"; mal=1; fi ;;
      color_source)
        if grep -qa color_source "$ESTUDIO_OBS_PLUGINS/image-source.so" 2>/dev/null; then
          echo "directo: fuente de color color_source: la trae el OBS del flake (image-source)"
        else echo "directo: la fuente color_source no está en el OBS del flake"; mal=1; fi ;;
      browser_source)
        if grep -qa browser_source "$ESTUDIO_OBS_PLUGINS/obs-browser.so" 2>/dev/null; then
          echo "directo: fuente de navegador browser_source: la trae el OBS del flake (obs-browser)"
        else echo "directo: la fuente browser_source no está en el OBS del flake"; mal=1; fi ;;
      *) echo "directo: fuente de tipo $id: el directo no la admite (solo la pantalla, el audio del limitador, el subtítulo con su franja y el chat)"; mal=1 ;;
    esac
  done
  # Audio: solo la fuente del limitador. Ni el audio del escritorio ni el micro (los globales de OBS), ni otra entrada.
  if jq -e 'keys | map(select(test("^(DesktopAudioDevice|AuxAudioDevice)"))) | length > 0' "$f" >/dev/null; then
    echo "directo: las escenas traen el audio del escritorio o el micro de OBS ($(jq -r 'keys | map(select(test("^(DesktopAudioDevice|AuxAudioDevice)"))) | join(" ")' "$f"))"
    mal=1
  fi
  while IFS=$'\t' read -r nombre disp; do
    if [ "$disp" = "$fuente" ]; then echo "directo: audio «$nombre»: $fuente (solo el limitador del estudio)"
    else echo "directo: audio «$nombre»: de «$disp», no del limitador ($fuente)"; mal=1; fi
  done < <(jq -r '.sources[] | select(.id == "pulse_input_capture") | [.name, (.settings.device_id // "")] | @tsv' "$f")
  jq -e '[.sources[] | select(.id == "pulse_input_capture")] | length > 0' "$f" >/dev/null ||
    { echo "directo: las escenas no tienen el audio del estudio"; mal=1; }
  # Vídeo: solo la pantalla del directo, sin el ratón; nunca la del escritorio (con advanced y server, xshm captura
  # otra pantalla X; sin ellos, la de quien abre OBS), salvo si quien emite lo pide (ESTUDIO_DIRECTO_PANTALLA).
  while IFS=$'\t' read -r nombre avanzado servidor cursor; do
    if [ "$avanzado" = true ] && [ "$servidor" = "$pantalla" ] && [ "$cursor" = false ]; then
      if [ -n "${ESTUDIO_DIRECTO_PANTALLA:-}" ]; then
        echo "directo: vídeo «$nombre»: el escritorio $servidor (ESTUDIO_DIRECTO_PANTALLA), sin el ratón;" \
          "zona ${ESTUDIO_DIRECTO_ZONA:-la pantalla entera}. Sale lo que se vea en él, avisos incluidos"
      else
        echo "directo: vídeo «$nombre»: la pantalla del directo ($servidor), sin el ratón; nunca la del escritorio"
      fi
    else
      echo "directo: vídeo «$nombre»: NO es la pantalla del directo (advanced $avanzado, server «$servidor», ratón $cursor)"; mal=1
    fi
  done < <(jq -r '.sources[] | select(.id == "xshm_input") |
    [.name, (.settings.advanced // false), (.settings.server // ""), (.settings | if has("show_cursor") then .show_cursor else true end)] | map(tostring) | @tsv' "$f")
  # Texto: solo el subtítulo, leído de su fichero (nunca un texto fijo escrito en la escena).
  while IFS=$'\t' read -r nombre de_fichero fichero; do
    if [ "$de_fichero" = true ] && [ "$fichero" = "$subtitulo" ]; then
      echo "directo: texto «$nombre»: el subtítulo, de $subtitulo (la cabecera de $subtitulo_de)"
    else echo "directo: texto «$nombre»: no lee el subtítulo (from_file $de_fichero, «$fichero»)"; mal=1; fi
  done < <(jq -r '.sources[] | select(.id == "text_ft2_source") | [.name, (.settings.from_file // false), (.settings.text_file // "")] | map(tostring) | @tsv' "$f")
  # Navegador: solo el chat de Twitch en su ventana aparte (de solo lectura, sin cuenta) y sin sonido.
  while IFS=$'\t' read -r nombre url audio; do
    if [[ $url =~ ^https://www\.twitch\.tv/popout/[A-Za-z0-9_]+/chat\?popout=$ ]] && [ "$audio" = false ]; then
      echo "directo: navegador «$nombre»: el chat de Twitch ($url), solo lectura y sin sonido"
    else echo "directo: navegador «$nombre»: no es el chat de Twitch sin sonido («$url», audio $audio)"; mal=1; fi
  done < <(jq -r '.sources[] | select(.id == "browser_source") | [.name, (.settings.url // ""), (.settings.reroute_audio // false)] | map(tostring) | @tsv' "$f")
  jq -e '[.sources[] | select(.id == "browser_source")] | length > 0' "$f" >/dev/null ||
    echo "directo: sin chat (no hay canal de Twitch: ESTUDIO_TWITCH_CANAL o ~/.config/estudio/twitch-canal)"
  return $mal
}

# Una sección de un .ini con estas claves (clave=valor), aunque ya estuvieran con otro valor; lo demás, igual.
pon_ini() {
  local f=$1 seccion=$2; shift 2
  mkdir -p "$(dirname "$f")"; touch "$f"
  awk -v s="[$seccion]" -v kv="$(printf '%s\n' "$@")" '
    BEGIN { n = split(kv, l, "\n"); for (i = 1; i <= n; i++) if (l[i] != "") { k = l[i]; sub(/=.*/, "", k); nuevo[k] = l[i]; orden[++m] = k } }
    function vuelca() { for (i = 1; i <= m; i++) if (!(orden[i] in puesto)) print nuevo[orden[i]]; hecho = 1 }
    /^\[/ { if (dentro && !hecho) vuelca(); dentro = ($0 == s); if (dentro) visto = 1 }
    dentro && /=/ { k = $0; sub(/=.*/, "", k); if (k in nuevo) { print nuevo[k]; puesto[k] = 1; next } }
    { print }
    END { if (dentro && !hecho) vuelca(); else if (!visto) { print s; vuelca() } }' "$f" > "$f.nuevo" && mv "$f.nuevo" "$f"
}

# La configuración de OBS en .data/directo/obs: sin asistente del primer arranque, el perfil «Estudio» (1920x1080 a
# 30 fps, el codificador, las grabaciones a video/) y las escenas. La clave, solo si está su fichero (y es 0600).
prepara_obs() {
  local pantalla=$1 cod v
  cod=$(codificador)
  IFS=. read -r a b c <<< "$ESTUDIO_OBS_VERSION"
  v=$(( (a << 24) | (b << 16) | ${c:-0} ))
  pon_ini "$obsdir/global.ini" General "LastVersion=$v"
  pon_ini "$obsdir/user.ini" General "FirstRun=true" "LastVersion=$v"
  local p="$obsdir/basic/profiles/Estudio/basic.ini"
  pon_ini "$p" General "Name=Estudio"
  pon_ini "$p" Video "BaseCX=$ancho" "BaseCY=$alto" "OutputCX=$salida_ancho" "OutputCY=$salida_alto" "ScaleType=lanczos" \
    "FPSType=0" "FPSCommon=30"
  pon_ini "$p" Audio "SampleRate=48000" "ChannelSetup=Stereo"
  pon_ini "$p" Output "Mode=Simple"
  pon_ini "$p" SimpleOutput "FilePath=$raiz/video" "RecFormat2=mkv" "StreamEncoder=$cod" "RecEncoder=$cod" \
    "RecQuality=Stream" "VBitrate=$video_kbps" "ABitrate=$audio_kbps" "FileNameWithoutSpace=true"
  mkdir -p "$obsdir/basic/scenes"
  escenas_para "$pantalla" "$pan_an" "$pan_al" > "$obsdir/basic/scenes/Estudio.json"
  # El servicio de emisión: el service.json del OBS de quien emite (ESTUDIO_TWITCH_SERVICIO), enlazado y nunca leído
  # ni copiado; si no, el fichero de la clave; si no, el que ya hubiera (la clave escrita en OBS) o uno sin clave.
  local servicio_json="$obsdir/basic/profiles/Estudio/service.json"
  if [ -n "$servicio" ]; then
    rm -f "$servicio_json"
    ln -s "$(realpath "$servicio")" "$servicio_json"
  elif [ -f "$clave" ]; then
    rm -f "$servicio_json"
    ( umask 077; jq -n --rawfile k "$clave" \
        '{ type: "rtmp_common", settings: { service: "Twitch", server: "auto", key: ($k | sub("\\s+$"; "")) } }' \
        > "$servicio_json" )
  elif [ ! -e "$servicio_json" ]; then
    ( umask 077; jq -n '{ type: "rtmp_common", settings: { service: "Twitch", server: "auto" } }' > "$servicio_json" )
  fi
  echo "$cod"
}

# Al cerrar OBS: si ha guardado el servicio (con la clave) encima del enlace, esa copia se borra; si es nuestro, 0600.
recoge_servicio() {
  local servicio_json="$obsdir/basic/profiles/Estudio/service.json"
  [ -f "$servicio_json" ] && [ ! -L "$servicio_json" ] || return 0
  if [ -n "$servicio" ]; then rm -f "$servicio_json"; else chmod 600 "$servicio_json"; fi
}

# El servicio de emisión: el de ESTUDIO_TWITCH_SERVICIO (que exista; no se lee) o la clave en su fichero (que sea de
# quien emite y solo suyo, 0600). La clave nunca se enseña.
comprueba_clave() {
  if [ -n "$servicio" ]; then
    if [ -f "$servicio" ] && [ -r "$servicio" ]; then
      echo "directo: Twitch: el servicio de OBS de $servicio (ESTUDIO_TWITCH_SERVICIO), enlazado: la clave ni se lee ni se copia"
      return 0
    fi
    echo "directo: Twitch: ESTUDIO_TWITCH_SERVICIO=$servicio no es un fichero que se pueda leer"; return 1
  fi
  if [ ! -e "$clave" ]; then
    echo "directo: clave de Twitch: no hay fichero ($clave); OBS la pide en Ajustes > Emisión, o créalo con chmod 600"
    return 0
  fi
  local permisos dueno
  permisos=$(stat -c %a "$clave") dueno=$(stat -c %u "$clave")
  if [ "$permisos" = 600 ] && [ "$dueno" = "$(id -u)" ]; then
    echo "directo: clave de Twitch: $clave (0600, tuya); no se enseña"
  else
    echo "directo: clave de Twitch: $clave tiene permisos $permisos (de $dueno): tiene que ser 0600 y tuya (chmod 600)"
    return 1
  fi
}

# Los argumentos de OBS: su perfil, sus escenas y sin diálogos; con --ensayo, graba al abrirse; con --emitir, emite.
argumentos_obs() { # uno por línea
  printf '%s\n' --multi --profile Estudio --collection Estudio --scene Directo --disable-shutdown-check \
    --disable-updater --disable-missing-files-check ${ensayo:+--startrecording} ${emitir:+--startstreaming}
}

# Los dos puertos del limitador (o los de ESTUDIO_DIRECTO_PUERTOS), si están.
puertos_limitador() {
  if [ -n "${ESTUDIO_DIRECTO_PUERTOS:-}" ]; then
    printf '%s\n%s\n' "${ESTUDIO_DIRECTO_PUERTOS%%,*}" "${ESTUDIO_DIRECTO_PUERTOS##*,}"
  else
    printf '%s\n%s\n' "limitador${ESTUDIO_SUFIJO:-}:Output L" "limitador${ESTUDIO_SUFIJO:-}:Output R"
  fi
}

if [ -n "$comprobar" ]; then
  mal=0
  for p in Xvfb xterm xdotool projectMSDL cava pw-loopback pw-link pactl jq; do
    if q=$(command -v "$p"); then echo "directo: $p: $q"; else echo "directo: falta $p"; mal=1; fi
  done
  echo "directo: OBS $ESTUDIO_OBS_VERSION: $ESTUDIO_OBS"
  echo "directo: codificador: $(codificador) (NVENC si hay codificador de NVIDIA; si no, x264)"
  tmpd=$(mktemp -d); trap 'rm -rf "$tmpd"' EXIT
  # La pantalla: una de mentira (:99, la del Xvfb) o el escritorio de ESTUDIO_DIRECTO_PANTALLA, con su tamaño.
  pc=":99" pan_an=$ancho pan_al=$alto
  if [ -n "${ESTUDIO_DIRECTO_PANTALLA:-}" ]; then
    pc=$ESTUDIO_DIRECTO_PANTALLA
    read -r pan_an pan_al < <(DISPLAY=$pc xdotool getdisplaygeometry 2>/dev/null) ||
      { echo "directo: no hay pantalla $pc (ESTUDIO_DIRECTO_PANTALLA)"; mal=1; }
  fi
  if ! zona_valida "$pan_an" "$pan_al"; then
    echo "directo: ESTUDIO_DIRECTO_ZONA=$ESTUDIO_DIRECTO_ZONA no es «X,Y,ANCHO,ALTO» dentro de ${pan_an}x$pan_al"; mal=1
  fi
  escenas_para "$pc" "$pan_an" "$pan_al" > "$tmpd/escenas.json"
  comprueba_escenas "$tmpd/escenas.json" "$pc" || mal=1
  comprueba_clave || mal=1
  # El perfil y el servicio que tendría OBS, hechos en un temporal (sin tocar .data): se dicen sin enseñar la clave.
  if [ "$mal" -eq 0 ]; then
    obsdir="$tmpd/obs-studio" pantalla=$pc prepara_obs "$pc" >/dev/null
    perfil="$tmpd/obs-studio/basic/profiles/Estudio"
    awk -F= '/^\[/ { s = $0 } (s == "[Video]" && $1 ~ /^Output/) || (s == "[SimpleOutput]" && $1 ~ /Bitrate$/) { printf "%s=%s ", $1, $2 }
      END { print "" }' "$perfil/basic.ini" | sed "s/^/directo: perfil de OBS: /; s/ $//"
    echo "directo: calidad $calidad: ${salida_ancho}x$salida_alto (escalada de ${ancho}x$alto) a $video_kbps kbps; audio AAC a $audio_kbps kbps; keyframe cada 2 s (el recomendado de Twitch, lo pone OBS)"
    if [ -L "$perfil/service.json" ]; then echo "directo: servicio de OBS: enlace a $(readlink "$perfil/service.json")"
    elif jq -e '(.settings.key // "") | length > 0' "$perfil/service.json" >/dev/null; then echo "directo: servicio de OBS: Twitch, con la clave del fichero (0600)"
    else echo "directo: servicio de OBS: Twitch, sin clave (se escribe en OBS)"; fi
  fi
  echo "directo: OBS se abriría con: $(argumentos_obs | paste -sd " ")"
  echo "directo: projectM se abriría con: $(argumentos_projectm | paste -sd " ") (y oyendo solo $fuente)"
  np=$(find "${ESTUDIO_PROJECTM_PRESETS:-/no-hay}" -name '*.milk' 2>/dev/null | wc -l)
  if [ "$np" -gt 0 ]; then echo "directo: projectM: $np presets en $ESTUDIO_PROJECTM_PRESETS, uno cada $preset_s s"
  else echo "directo: projectM: no hay presets en «${ESTUDIO_PROJECTM_PRESETS:-}» (solo enseñaría el logo)"; mal=1; fi
  if [ -n "$emitir" ]; then echo "directo: --emitir: OBS empieza a emitir solo al abrirse (--startstreaming)"
  else echo "directo: sin --emitir: el botón de emitir lo pulsa quien emite"; fi
  echo "directo: la configuración de OBS, en .data/directo/obs (no en ~/.config/obs-studio); las grabaciones, en video/"
  [ -n "$cancion" ] && echo "directo: la canción: $cancion"
  [ "$mal" -eq 0 ] && echo "directo: comprobado"
  exit $mal
fi

# --- El directo de verdad ---
mapfile -t lim < <(puertos_limitador)
if ! pw-link -o 2>/dev/null | grep -qxF "${lim[0]}" || ! pw-link -o 2>/dev/null | grep -qxF "${lim[1]}"; then
  echo "directo: no está el limitador del estudio (${lim[0]}, ${lim[1]}): levanta el estudio (nix run .#ide o .#dev)" >&2
  exit 1
fi
if pactl list short sources 2>/dev/null | awk '{ print $2 }' | grep -qxF "$fuente"; then
  echo "directo: ya hay una fuente $fuente: ¿otro directo abierto?" >&2
  exit 1
fi
comprueba_clave >&2 || exit 1
mkdir -p "$datos"

pids=()
para() {
  trap - EXIT INT TERM
  recoge_servicio
  for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done
  wait 2>/dev/null
}
trap para EXIT
trap 'exit 130' INT TERM

# La pantalla del directo: Xvfb elige un número libre y lo escribe en el descriptor 5. Con ESTUDIO_DIRECTO_PANTALLA
# (p. ej. «:0»), el escritorio de quien emite: no se abre ni se coloca nada (el editor, projectM, cava y el panel ya
# están en el escritorio que se vea) y se emite esa pantalla, o la parte de ESTUDIO_DIRECTO_ZONA.
pan_an=$ancho pan_al=$alto
if [ -n "${ESTUDIO_DIRECTO_PANTALLA:-}" ]; then
  pantalla=$ESTUDIO_DIRECTO_PANTALLA
  read -r pan_an pan_al < <(DISPLAY=$pantalla xdotool getdisplaygeometry 2>/dev/null) ||
    { echo "directo: no hay pantalla $pantalla (ESTUDIO_DIRECTO_PANTALLA)" >&2; exit 1; }
  zona_valida "$pan_an" "$pan_al" || {
    echo "directo: ESTUDIO_DIRECTO_ZONA=$ESTUDIO_DIRECTO_ZONA no es «X,Y,ANCHO,ALTO» dentro de ${pan_an}x$pan_al" >&2
    exit 1
  }
  date > "$datos/pantalla"
else
  rm -f "$datos/pantalla"
  Xvfb -displayfd 5 -screen 0 "${ancho}x${alto}x24" -nolisten tcp 5>"$datos/pantalla" >"$datos/xvfb.log" 2>&1 &
  pids+=($!)
  for _ in $(seq 100); do [ -s "$datos/pantalla" ] && break; sleep 0.1; done
  [ -s "$datos/pantalla" ] || { echo "directo: la pantalla del directo (Xvfb) no arranca: $datos/xvfb.log" >&2; exit 1; }
  pantalla=":$(tr -dc 0-9 < "$datos/pantalla")"
fi

# La fuente de audio: un loopback de PipeWire (entrada sin enchufar sola; salida, una fuente de audio con prioridad
# mínima, para que nunca pase a ser el micro por defecto de nadie).
pw-loopback -n "$fuente" \
  --capture-props="{ node.name = \"$fuente-entrada\" node.description = \"Estudio: directo (entrada)\" node.autoconnect = false media.class = Stream/Input/Audio }" \
  --playback-props="{ node.name = \"$fuente\" node.description = \"$descripcion\" media.class = Audio/Source node.autoconnect = false node.virtual = true priority.session = 1 priority.driver = 1 }" \
  >"$datos/fuente.log" 2>&1 &
pids+=($!)
for _ in $(seq 50); do pw-link -i 2>/dev/null | grep -qxF "$fuente-entrada:input_FR" && break; sleep 0.1; done

# Los cables de la fuente: los dos del limitador, y ninguno más (si aparece otro, se quita).
cables() {
  local entrada=("$fuente-entrada:input_FL" "$fuente-entrada:input_FR") i a b hay
  while true; do
    # Los enlaces que llegan a la entrada, «origen<tab>destino» (pw-link -l: el puerto y, debajo, «|<- origen»).
    hay=$(pw-link -l 2>/dev/null | awk '/^[^ ]/ { p = $0; next } /\|<-/ { sub(/^ *\|<- */, ""); print $0 "\t" p }')
    for i in 0 1; do
      grep -qxF "${lim[$i]}"$'\t'"${entrada[$i]}" <<< "$hay" || pw-link "${lim[$i]}" "${entrada[$i]}" >/dev/null 2>&1
    done
    while IFS=$'\t' read -r a b; do
      case "$b" in "${entrada[0]}" | "${entrada[1]}") ;; *) continue ;; esac
      if [ "$a" != "${lim[0]}" ] && [ "$a" != "${lim[1]}" ]; then
        pw-link -d "$a" "$b" >/dev/null 2>&1 && echo "directo: quito un cable que no es del limitador: $a -> $b"
      fi
    done <<< "$hay"
    sleep 2
  done
}
cables >"$datos/cables.log" 2>&1 &
pids+=($!)

if [ -z "${ESTUDIO_DIRECTO_PANTALLA:-}" ]; then
# Las tres ventanas, en la pantalla del directo. Sin gestor de ventanas, se colocan con xdotool, y no una vez: Spacemacs
# cambia el tamaño de su ventana al acabar de cargar. Cada 3 s, cada una a su sitio y projectM y cava por encima.
ventanas() { # «PID X Y ANCHO ALTO» por línea
  local pid x y an al w
  while true; do
    while read -r pid x y an al; do
      w=$(DISPLAY=$pantalla xdotool search --onlyvisible --pid "$pid" 2>/dev/null | head -1)
      [ -n "$w" ] || continue
      DISPLAY=$pantalla xdotool windowmove "$w" "$x" "$y" windowsize "$w" "$an" "$al" >/dev/null 2>&1
      [ "$x" -eq 0 ] || DISPLAY=$pantalla xdotool windowraise "$w" >/dev/null 2>&1
    done <<< "$1"
    sleep 3
  done
}
letra=${ESTUDIO_DIRECTO_LETRA:-200}
# El editor del directo también sigue a la canción que suena (la que apunten .#tocar, .#grabar o F5; estudio.el).
DISPLAY=$pantalla ESTUDIO_DATOS="$datos/editor" ESTUDIO_VIGILA_CANCION="${ESTUDIO_DATA:-$raiz/.data}/cancion" "$ESTUDIO_EDITOR" \
  --eval "(progn (set-face-attribute 'default nil :height $letra) (global-auto-revert-mode 1))" \
  ${cancion:+"$cancion"} >"$datos/editor.log" 2>&1 &
pids+=($!); ed=$!
# projectM, con los presets del flake y la fuente del directo por su descripción (-d). Con eso no basta: SDL (por
# PipeWire) a veces coge el micro por defecto, y PULSE_SOURCE no le hace nada. Así que, como a la fuente, sus cables los
# vigila un bucle: solo estudio-directo, y lo demás, fuera (plan_projectm).
mapfile -t pm_args < <(argumentos_projectm)
DISPLAY=$pantalla XDG_CONFIG_HOME="$datos/projectm" projectMSDL "${pm_args[@]}" >"$datos/projectm.log" 2>&1 &
pids+=($!); pm=$!
cables_projectm() {
  local signo a b
  while kill -0 "$pm" 2>/dev/null; do
    while IFS=$'\t' read -r signo a b; do
      case "$signo" in
        +) pw-link "$a" "$b" >/dev/null 2>&1 && echo "directo: projectM oye $a" ;;
        -) pw-link -d "$a" "$b" >/dev/null 2>&1 && echo "directo: le quito a projectM un cable que no es del directo: $a -> $b" ;;
      esac
    done < <(pw-link -l 2>/dev/null | plan_projectm)
    sleep 2
  done
}
cables_projectm >"$datos/projectm-cables.log" 2>&1 &
pids+=($!)
sed "s|^source = .*|source = $fuente|" "$ESTUDIO_CAVA_CONF" > "$datos/cava.conf"
DISPLAY=$pantalla xterm -bg black -fg white -fa Monospace -fs 12 -geometry 80x24 -e cava -p "$datos/cava.conf" \
  >"$datos/cava.log" 2>&1 &
pids+=($!); cv=$!
ventanas "$ed 0 0 1280 $alto
$pm 1280 0 640 540
$cv 1280 540 640 540" >"$datos/ventanas.log" 2>&1 &
pids+=($!)
fi

# El subtítulo, antes de abrir OBS: así, al abrirse, su fuente de texto ya tiene fichero.
subtitulos >"$datos/subtitulo.log" 2>&1 &
pids+=($!)
for _ in $(seq 30); do [ -e "$subtitulo" ] && break; sleep 0.1; done
mkdir -p "$raiz/video"
cod=$(prepara_obs "$pantalla")
if ! comprueba_escenas "$obsdir/basic/scenes/Estudio.json" "$pantalla" >"$datos/escenas.log"; then
  cat "$datos/escenas.log" >&2; exit 1
fi
echo "directo: pantalla del directo $pantalla (editor, projectM y cava); audio, $fuente (solo el limitador); codificador $cod" >&2
if [ -n "$ensayo" ]; then
  echo "directo: ENSAYO: OBS graba en video/ y no emite; ciérralo para acabar" >&2
elif [ -n "$emitir" ]; then
  echo "directo: EMITIENDO: OBS empieza a emitir solo al abrirse (--emitir); ciérralo para acabar" >&2
else
  echo "directo: OBS abierto con la escena Directo. El botón «Iniciar transmisión» lo pulsas tú; ciérralo para acabar" >&2
fi
# NVENC: OBS lo prueba con su ayudante obs-nvenc-test, que en nixpkgs no lleva la ruta del driver: sin ella no encuentra
# libnvidia-encode y OBS se queda en x264 sin decir nada en la ventana. Se le da por el entorno.
driver=""
[ "$cod" != nvenc ] || [ ! -d /run/opengl-driver/lib ] || driver=/run/opengl-driver/lib
mapfile -t args < <(argumentos_obs)
LD_LIBRARY_PATH="${driver}${LD_LIBRARY_PATH:+${driver:+:}$LD_LIBRARY_PATH}" \
  XDG_CONFIG_HOME="$datos/obs" "$ESTUDIO_OBS" "${args[@]}" >"$datos/obs.log" 2>&1
[ -z "$ensayo" ] || echo "directo: el ensayo, en $(find "$raiz/video" -name "*.mkv" -newer "$datos/pantalla" 2>/dev/null | sort | tail -1)" >&2

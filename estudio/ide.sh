#!/usr/bin/env bash
# ide.sh: el estudio entero en una orden («nix run .#ide»). Lo lanza Nix en la raíz del proyecto.
#
#   ide [CANCION]               zellij con el layout del estudio (estudio/ide.kdl) y, además, las apps gráficas:
#                               qpwgraph (cables), ebumeter (loudness EBU R128), projectM (visualizador), audacity
#                               (muestras) y Carla con el rack a la vista. --full es lo mismo
#   ide --terminal [CANCION]    solo zellij: el agente o la shell, el editor con la canción, el compás que suena
#                               (compás, tempo y sección de la cabecera), el panel y cava
#   ide ... --sin X[,Y]         sin esas apps gráficas (qpwgraph, medidor, projectm, muestras, carla)
#   ide --solo-apps             solo las apps gráficas (sin zellij ni levantar dev): para reabrir alguna
#   ide ... --comprobar         sin abrir nada: el layout es válido (zellij lo arranca en seco, con los panes en
#                               pausa), cada programa de los panes y de las apps sale del flake y las apps arrancan
#                               (--version o --help, sin pantalla). Sale con 1 si algo falla
#   ide herramientas [--comprobar]   las herramientas del estudio: de terminal y gráficas, de dónde salen y si arrancan
#   ide pane NOMBRE [ARGS]      lo que corre cada pane (lo usa el layout); ide abre APP, una app (la usa ide)
#
# Si «nix run .#dev» no está levantado, lo levanta en segundo plano (registro en .data/ide/dev.log), salvo si hay
# otro estudio en marcha (el puerto de SuperDirt ocupado o un rack en el grafo): entonces no levanta nada. Dentro de zellij
# abre una pestaña nueva; fuera, una sesión «estudio-<proyecto>» (o se engancha a ella si ya existe). Las apps
# gráficas no se duplican: cada una guarda su PID en .data/ide/ y, si sigue viva, no se vuelve a abrir. Van a su
# escritorio (EWMH, sin depender del gestor de ventanas; ESTUDIO_APPS_ESCRITORIO=N, por defecto el siguiente al
# actual, o «no»), y la terminal se queda sola en el suyo. Audacity, con su configuración en .data/ide/audacity.
#
# ESTUDIO_AGENTE: lo que corre en el pane de la izquierda (por ejemplo «claude --agent compositor»); por defecto, una
# shell fish sin configuración. Nix pone ESTUDIO_IDE_PATH (los bin del flake: lo único que usan los panes y las apps),
# ESTUDIO_EDITOR, ESTUDIO_DEV, ESTUDIO_RACK_BIN, ESTUDIO_COMPAS_BIN, ESTUDIO_IDE_KDL, ESTUDIO_ZELLIJ_CONF y
# ESTUDIO_CAVA_CONF.
set -uo pipefail
: "${ESTUDIO_IDE_PATH:?se lanza con nix run .#ide}" "${ESTUDIO_IDE_KDL:?se lanza con nix run .#ide}"
: "${ESTUDIO_IDE_BIN:?se lanza con nix run .#ide}"

raiz=$PWD
# El plato (estudio/plato.sh, ESTUDIO_PLATO): su carpeta de datos, sus puertos y su sesión de zellij. Con
# ESTUDIO_PLATO=b, un segundo estudio al lado del primero.
datos="${ESTUDIO_DATA:-$raiz/.data}/ide"
sock="${ESTUDIO_DATA:-$raiz/.data}/process-compose.sock"
d_ide=${datos#"$raiz"/}
# Los programas del flake van delante; lo demás (lo que ponga ESTUDIO_AGENTE), detrás.
export PATH="$ESTUDIO_IDE_PATH:$PATH"

# Dónde está un programa, si sale de los bin del flake; si no, nada.
del_flake() {
  local p d
  p=$(command -v "$1" 2>/dev/null) || return 1
  d=$(dirname "$p")
  case ":$ESTUDIO_IDE_PATH:" in *":$d:"*) echo "$p" ;; *) return 1 ;; esac
}

# Las apps gráficas: nombre, programa y argumentos para abrirla; y cómo se comprueba que arranca sin pantalla.
apps="qpwgraph medidor projectm muestras carla"
app_programa() {
  case "$1" in
    qpwgraph) echo qpwgraph ;;
    medidor) echo ebumeter ;;
    projectm) echo projectMSDL ;;
    muestras) echo audacity ;;
    carla) echo carla-control ;;
  esac
}
# Con exec hasta el final: el PID que se guarda es el de la app (para no duplicarla y para poder cerrarla).
app_abre() {
  case "$1" in
    medidor) exec pw-jack ebumeter ;;
    projectm) PULSE_SOURCE="$(pactl get-default-sink 2>/dev/null).monitor" exec projectMSDL ;;
    carla) exec "$ESTUDIO_RACK_BIN" ver ;;
    muestras)
      prepara_muestras "$datos/audacity"
      XDG_CONFIG_HOME="$datos/audacity/config" XDG_DATA_HOME="$datos/audacity/datos" \
        XDG_CACHE_HOME="$datos/audacity/cache" exec audacity ;;
    *) exec "$(app_programa "$1")" ;;
  esac
}

# Una sección de un .ini con estas claves (clave=valor), aunque ya estuvieran con otro valor; lo demás, igual.
pon_ini() {
  local f=$1 seccion=$2; shift 2
  mkdir -p "$(dirname "$f")"; touch "$f"
  awk -v s="[$seccion]" -v kv="$(printf '%s\n' "$@")" '
    BEGIN { n = split(kv, l, "\n"); for (i = 1; i <= n; i++) if (l[i] != "") { k = l[i]; sub(/=.*/, "", k); nuevo[k] = l[i]; orden[++m] = k } }
    function suelta() { for (i = 1; i <= m; i++) print nuevo[orden[i]]; puesto = 1 }
    /^\[/ { if (dentro) suelta(); dentro = ($0 == s) }
    { if (dentro) { k = $0; sub(/=.*/, "", k); if (k in nuevo) next } print }
    END { if (dentro) suelta(); else if (!puesto) { print s; suelta() } }' "$f" > "$f.nuevo" && mv "$f.nuevo" "$f"
}

# Audacity 4, con su configuración en .data (no en el HOME): sin el asistente de la primera vez ni la bienvenida,
# sin buscar actualizaciones y sin mandar datos de uso (los informes de fallos ya vienen apagados en el de Nix). La
# bienvenida sale con cada versión nueva: se marca como vista la versión que hay («4.0.0.», como la escribe él).
prepara_muestras() {
  local v
  v=$(audacity --version 2>/dev/null </dev/null | awk '{print $NF; exit}')
  pon_ini "$1/config/Audacity/Audacity4.ini" application hasCompletedFirstLaunchSetup=true checkForUpdate=false \
    sendAnonymousUsageInfo=false welcomeDialogShowOnStartup=false "welcomeDialogLastShownVersion=$v."
  pon_ini "$1/config/Audacity/Audacity4.ini" General SendAnonymousUsageInfo=false
}

# Que Audacity sale preconfigurado: la configuración de prepara_muestras lleva sus claves, y la versión vista es la que
# hay. Audacity 4 necesita pantalla (abre X aunque se le pida offscreen); que de verdad no abre el asistente ni la
# bienvenida ni busca actualizaciones lo prueba la suite con una pantalla Xvfb (ESTUDIO_IDE_MUESTRAS_REAL=1 aquí).
comprueba_muestras() {
  local d="$datos/comprobar-audacity" f v k r
  rm -rf "$d"; prepara_muestras "$d"
  f="$d/config/Audacity/Audacity4.ini"
  v=$(audacity --version 2>/dev/null </dev/null | awk '{print $NF; exit}')
  for k in hasCompletedFirstLaunchSetup=true checkForUpdate=false sendAnonymousUsageInfo=false \
    welcomeDialogShowOnStartup=false "welcomeDialogLastShownVersion=$v."; do
    awk -v k="$k" '/^\[/ { s = $0 } s == "[application]" && $0 == k { hay = 1 } END { exit !hay }' "$f" ||
      { echo "ide: app muestras: NO sale preconfigurada (falta $k en [application])"; return 1; }
  done
  if [ -n "${ESTUDIO_IDE_MUESTRAS_REAL:-}" ]; then
    XDG_CONFIG_HOME="$d/config" XDG_DATA_HOME="$d/datos" XDG_CACHE_HOME="$d/cache" \
      timeout "${ESTUDIO_IDE_ESPERA_MUESTRAS:-20}" audacity -d > "$d/registro" 2>&1 </dev/null
    r=$(sed 's/\x1b\[[0-9;]*m//g' "$d/registro" |
      grep -oE "audacity://(firstLaunchSetup|welcomedialog)|updates\.audacityteam\.org|muse://update[a-z/]*" | sort -u | tr '\n' ' ')
    if ! grep -q "try open uri" "$d/registro"; then
      echo "ide: app muestras: no se ha abierto (registro en $d/registro)"; return 1
    elif [ -n "$r" ]; then
      echo "ide: app muestras: NO sale preconfigurada, abre: $r"; return 1
    fi
    echo "ide: app muestras: abierta de verdad, sin asistente, sin bienvenida y sin buscar actualizaciones"
  fi
  echo "ide: app muestras: preconfigurada en $d_ide/audacity (sin asistente, sin bienvenida, sin buscar actualizaciones ni mandar datos de uso)"
}

# Escritorios (EWMH, el estándar de los gestores de ventanas; no depende de cuál): las apps gráficas a su escritorio,
# y la terminal se queda sola en el suyo. ESTUDIO_APPS_ESCRITORIO: el número del escritorio (desde 0) o «no»; por
# defecto, el siguiente al actual. Sin gestor EWMH (o con un solo escritorio), no se mueve nada.
escritorio_apps() {
  local v=${ESTUDIO_APPS_ESCRITORIO:-siguiente} n act
  [ "$v" = no ] && return 1
  wmctrl -m >/dev/null 2>&1 || return 1
  n=$(wmctrl -d 2>/dev/null | wc -l); act=$(wmctrl -d 2>/dev/null | awk '$2 == "*" { print $1; exit }')
  [ "$n" -gt 1 ] || return 1
  if [ "$v" = siguiente ]; then echo $(( (${act:-0} + 1) % n )); return 0; fi
  [[ $v =~ ^[0-9]+$ ]] && [ "$v" -lt "$n" ] || return 1
  echo "$v"
}

# Las ventanas de un PID: su id de X, una por línea.
ventanas_de() { wmctrl -l -p 2>/dev/null | awk -v p="$1" '$3 == p { print $1 }'; }

titulo_rack="Estudio: el rack (Carla, las capas de instrumentos)"

# Lo que hace «ide coloca PID APP [ESCRITORIO]» en segundo plano: espera (hasta 30 s) a que salgan las ventanas de la
# app y las manda a su escritorio. A Carla, además, le pone y le mantiene el título (lo cambia él al conectarse).
coloca() {
  wmctrl -m >/dev/null 2>&1 || return 0
  [ -z "${ESTUDIO_IDE_TRAZA:-}" ] || set -x
  local pid=$1 app=$2 esc=${3:-} w ws="" t
  for _ in $(seq 60); do
    kill -0 "$pid" 2>/dev/null || return 0
    ws=$(ventanas_de "$pid"); [ -n "$ws" ] && break
    sleep 0.5
  done
  if [ -n "$esc" ]; then for w in $ws; do wmctrl -i -r "$w" -t "$esc"; done; fi
  [ "$app" = carla ] || return 0
  while kill -0 "$pid" 2>/dev/null; do
    for w in $(ventanas_de "$pid"); do
      t=$(wmctrl -l 2>/dev/null | awk -v w="$w" '$1 == w { $1 = $2 = $3 = ""; sub(/^ +/, ""); print; exit }')
      case "$t" in Carla-Control*) wmctrl -i -r "$w" -N "$titulo_rack" ;; esac
    done
    sleep 2
  done
}

# Las herramientas: las de terminal (también en el PATH de los panes) y las gráficas (también en nix develop).
terminal="zellij fish cava process-compose pulsemixer pw-top sox"
graficas="qpwgraph ebumeter sonic-visualiser projectMSDL audacity samplv1_jack drumkv1_jack hydrogen carla-control"

# Si arranca sin pantalla: --version o --help (o -h) en 10 s, sin DISPLAY ni WAYLAND_DISPLAY.
arranca() {
  local p=$1 o
  for a in --version --help -h; do
    o=$(env -u DISPLAY -u WAYLAND_DISPLAY QT_QPA_PLATFORM=offscreen SDL_VIDEODRIVER=dummy \
      timeout 10 "$p" "$a" 2>&1 </dev/null) && { head -1 <<< "$o"; return 0; }
    grep -qiE "unknown|error|invalid|can't open|cannot open" <<< "$o" && continue
    grep -qiE "usage|[0-9]+\.[0-9]+" <<< "$o" && { grep -iE -m1 "usage|[0-9]+\.[0-9]+" <<< "$o"; return 0; }
  done
  return 1
}

comprueba_herramientas() {
  local mal=0 h p v
  for h in $terminal $graficas; do
    if ! p=$(del_flake "$h"); then
      echo "ide: herramienta $h: NO sale del flake ($(command -v "$h" 2>/dev/null || echo "no está"))"; mal=1; continue
    fi
    if v=$(arranca "$p"); then
      echo "ide: herramienta $h: $p (arranca: $v)"
    else
      echo "ide: herramienta $h: $p NO arranca (ni --version ni --help)"; mal=1
    fi
  done
  return $mal
}

# KDL: una cadena entre comillas.
kdl() { local s=${1//\\/\\\\}; printf '%s' "${s//\"/\\\"}"; }

# El layout de verdad: las marcas rellenas. Con «pausa», los panes no arrancan (start_suspended): para comprobar.
genera_layout() {
  local cancion=$1 pausa=$2 susp=""
  [ "$pausa" = si ] && susp="start_suspended true"
  sed -e "s|@RAIZ@|$(kdl "$raiz")|" -e "s|@PANE@|$(kdl "$ESTUDIO_IDE_BIN")|" \
    -e "s|@AGENTE@|$(kdl "${ESTUDIO_AGENTE:-}")|" -e "s|@CANCION@|$(kdl "$cancion")|" \
    -e "s|@SUSPENDIDO@|$susp|" "$ESTUDIO_IDE_KDL"
}

# zellij con la configuración del estudio, sin leer la del usuario ni escribir en su HOME.
zj() {
  mkdir -p "$datos/zellij/config" "$datos/zellij/cache" "$datos/zellij/datos"
  cp -f "$ESTUDIO_ZELLIJ_CONF" "$datos/zellij/config/config.kdl"; chmod u+w "$datos/zellij/config/config.kdl"
  ZELLIJ_CONFIG_DIR="$datos/zellij/config" XDG_CACHE_HOME="$datos/zellij/cache" XDG_DATA_HOME="$datos/zellij/datos" \
    zellij "$@"
}

# El layout, válido: zellij lo arranca en seco (en un pty, con los panes en pausa), se lee y se cierra la sesión.
comprueba_layout() {
  local cancion=$1 kdlf sesion salida n
  kdlf="$datos/comprobar.kdl"
  genera_layout "$cancion" si > "$kdlf"
  local mal=0
  for nombre in agente editor compas panel cava; do
    case "$nombre" in
      agente) p=fish ;; editor) p="" ;; compas) p="" ;; panel) p=process-compose ;; cava) p=cava ;;
    esac
    if [ "$nombre" = compas ]; then
      case "$ESTUDIO_COMPAS_BIN" in /nix/store/*) echo "ide: pane compas: $ESTUDIO_COMPAS_BIN" ;;
        *) echo "ide: pane compas: $ESTUDIO_COMPAS_BIN NO sale del flake"; mal=1 ;; esac
    elif [ -n "$p" ]; then
      if q=$(del_flake "$p"); then echo "ide: pane $nombre: $q"; else echo "ide: pane $nombre: $p NO sale del flake"; mal=1; fi
    else
      case "$ESTUDIO_EDITOR" in /nix/store/*) echo "ide: pane editor: $ESTUDIO_EDITOR" ;;
        *) echo "ide: pane editor: $ESTUDIO_EDITOR NO sale del flake"; mal=1 ;; esac
    fi
  done
  [ -z "${ESTUDIO_AGENTE:-}" ] || echo "ide: pane agente: ${ESTUDIO_AGENTE} (ESTUDIO_AGENTE: lo pones tú)"
  if q=$(del_flake zellij); then echo "ide: zellij: $q"; else echo "ide: zellij NO sale del flake"; mal=1; fi
  sesion="estudio-comprobar-$$"
  salida="$datos/comprobar.log"
  mkdir -p "$datos/zellij/config" "$datos/zellij/cache" "$datos/zellij/datos"
  cp -f "$ESTUDIO_ZELLIJ_CONF" "$datos/zellij/config/config.kdl"; chmod u+w "$datos/zellij/config/config.kdl"
  (unset ZELLIJ ZELLIJ_SESSION_NAME ZELLIJ_PANE_ID
    timeout 15 script -qec "$(printf '%q ' env ZELLIJ_CONFIG_DIR="$datos/zellij/config" \
      XDG_CACHE_HOME="$datos/zellij/cache" XDG_DATA_HOME="$datos/zellij/datos" \
      zellij -n "$kdlf" -s "$sesion")" /dev/null > "$salida" 2>&1 &
    for i in $(seq 50); do
      [ "$i" -gt 0 ] || break
      zj -s "$sesion" action dump-layout > "$datos/comprobar.dump" 2>/dev/null && break
      grep -q "Failed to parse" "$salida" 2>/dev/null && break
      sleep 0.2
    done
    zj kill-session "$sesion" >/dev/null 2>&1; zj delete-session "$sesion" --force >/dev/null 2>&1
    wait) 2>/dev/null
  if grep -q "Failed to parse" "$salida" 2>/dev/null; then
    echo "ide: el layout NO es válido:"
    sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' "$salida" | tr -cd '[:print:]\n' | grep -v '^\s*$' | head -12
    return 1
  fi
  # Cada pane lanza «ide pane NOMBRE» con un nombre que existe (si no, el pane volvería a abrir el estudio entero).
  n=$(grep -cE '^ *args "pane" "(agente|editor|compas|panel|cava)"' "$datos/comprobar.dump" 2>/dev/null)
  if [ "${n:-0}" -ge 5 ]; then
    echo "ide: layout válido: zellij lo arranca con $n panes (agente, editor, compás, panel y cava)"
  else
    echo "ide: el layout no tiene sus 5 panes «ide pane NOMBRE» (tiene ${n:-0}):"
    grep -E 'command=|args' "$datos/comprobar.dump" 2>/dev/null | head -12
    sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' "$salida" | tr -cd '[:print:]\n' | grep -v '^\s*$' | head -12
    return 1
  fi
  return $mal
}

levantado() { [ -S "$sock" ] && process-compose process list -U -u "$sock" >/dev/null 2>&1; }
# Otro estudio que no es el de este proyecto (otro dev, a mano o de otra carpeta): ide no levanta uno encima. Dice qué
# hay; nada si está libre. Mira el puerto de SuperDirt y si hay un limitador (un rack) en el grafo de audio.
ajeno() {
  local p="${ESTUDIO_PUERTO:-57120}" m=""
  ss -Hlun "sport = :$p" 2>/dev/null | grep -q . && m="el puerto $p (el de SuperDirt) está ocupado"
  pw-link -o 2>/dev/null | grep -q "^limitador${ESTUDIO_SUFIJO:-}:" && m="${m:+$m; }hay un rack (limitador${ESTUDIO_SUFIJO:-}) en el grafo de audio"
  [ -n "$m" ] && echo "$m"
}

# Qué hacer con la sesión del estudio, por la lista de «zellij list-sessions -n» (en la entrada): «engancha» si está
# viva; «borra-y-crea» si solo queda muerta (EXITED): resucitada, zellij deja sus panes en pausa («Waiting to run») y
# relanza el proceso que corría en cada uno sin su envoltorio (el emacs sin SPACEMACSDIR: el asistente de primera vez
# de Spacemacs); «crea» si no está. La configuración del estudio ya no serializa (zellij.kdl), pero las de antes sí.
que_sesion() {
  awk -v s="$1" '$1 == s { m = (/\(EXITED/ ? "borra-y-crea" : "engancha") } END { print (m ? m : "crea") }'
}

case "${1:-}" in
  pane)
    shift; nombre=${1:-}; shift
    # Si zellij arrancó desde algo sin terminal de verdad (TERM=dumb), el editor y el panel no se pintan.
    case "${TERM:-dumb}" in dumb|"") export TERM=xterm-256color ;; esac
    case "$nombre" in
      agente)
        if [ -n "${1:-}" ]; then exec fish --no-config -c "$1"; fi
        exec fish --no-config ;;
      editor)
        # El editor del layout sigue a la canción que suena: abre la que apunten .#tocar, .#grabar o F5 (estudio.el).
        export ESTUDIO_VIGILA_CANCION="${ESTUDIO_DATA:-$raiz/.data}/cancion"
        if [ -n "${1:-}" ]; then exec "$ESTUDIO_EDITOR" -nw "$1"; fi
        exec "$ESTUDIO_EDITOR" -nw ;;
      panel)
        until levantado; do echo "ide: esperando al estudio (nix run .#dev)…"; sleep 2; done
        exec process-compose attach -U -u "$sock" ;;
      compas) exec "$ESTUDIO_COMPAS_BIN" pane-estado "${1:-}" ;;
      cava) exec cava -p "$ESTUDIO_CAVA_CONF" ;;
      *) echo "ide: pane $nombre no existe" >&2; exit 2 ;;
    esac ;;
  sesion) que_sesion "${2:-}"; exit 0 ;;
  abre) app_abre "${2:-}" ;;
  coloca) coloca "${2:-}" "${3:-}" "${4:-}"; exit 0 ;;
  herramientas)
    if [ "${2:-}" = --comprobar ]; then comprueba_herramientas; exit; fi
    echo "De terminal (también en los panes de nix run .#ide): $terminal"
    echo "Gráficas (también en nix develop): $graficas"
    echo "De dónde sale cada una y si arranca: nix run .#herramientas -- --comprobar"
    exit 0 ;;
esac

modo=completo comprobar=no cancion="" sin="" solo_apps=no
while [ $# -gt 0 ]; do
  case "$1" in
    --terminal) modo=terminal ;;
    --full) modo=completo ;;
    --solo-apps) solo_apps=si ;;
    --comprobar) comprobar=si ;;
    --sin) shift; sin=",${1:-},"; ;;
    --sin=*) sin=",${1#--sin=}," ;;
    -h|--help) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "ide: no conozco $1 (uso: nix run .#ide -- [--terminal] [--solo-apps] [--sin X,Y] [--comprobar] [CANCION])" >&2; exit 2 ;;
    *) cancion=$1 ;;
  esac
  shift
done
[ -z "$cancion" ] || [ -f "$cancion" ] || { echo "ide: la canción «$cancion» no existe" >&2; exit 2; }
for a in ${sin//,/ }; do
  case " $apps " in *" $a "*) ;; *) echo "ide: --sin $a: no es una app (son: $apps)" >&2; exit 2 ;; esac
done
mkdir -p "$datos"

elegidas=""
if [ "$modo" = completo ]; then
  for a in $apps; do case "$sin" in *",$a,"*) ;; *) elegidas="$elegidas $a" ;; esac; done
fi

if [ "$comprobar" = si ]; then
  mal=0
  comprueba_layout "$cancion" || mal=1
  for a in $elegidas; do
    p=$(app_programa "$a")
    if ! q=$(del_flake "$p"); then echo "ide: app $a ($p) NO sale del flake"; mal=1; continue; fi
    if v=$(arranca "$q"); then echo "ide: app $a: $q (arranca: $v)"; else echo "ide: app $a: $q NO arranca"; mal=1; fi
    if [ "$a" = muestras ]; then comprueba_muestras || mal=1; fi
  done
  [ "$modo" = terminal ] && echo "ide: modo terminal: sin apps gráficas"
  if levantado; then echo "ide: estudio: el de este proyecto ya está levantado"
  elif otro=$(ajeno); then echo "ide: estudio: NO lo levantaría: $otro"; mal=1
  else echo "ide: estudio: no hay otro en marcha (puerto ${ESTUDIO_PUERTO:-57120} libre, sin rack en el grafo): lo levantaría"; fi
  if q=$(del_flake wmctrl); then echo "ide: escritorios: $q"; else echo "ide: escritorios: wmctrl NO sale del flake"; mal=1; fi
  if [ -n "$elegidas" ]; then
    if esc=$(escritorio_apps); then echo "ide: escritorios: las apps irían al escritorio $esc (ESTUDIO_APPS_ESCRITORIO)"
    else echo "ide: escritorios: no muevo las apps (sin gestor de ventanas EWMH, con un solo escritorio o ESTUDIO_APPS_ESCRITORIO=no)"; fi
  fi
  [ "$mal" -eq 0 ] && echo "ide: comprobado (modo $modo)"
  exit $mal
fi

# El estudio: si no está levantado, en segundo plano (sin terminal, process-compose va sin TUI).
if [ "$solo_apps" = no ] && ! levantado; then
  if otro=$(ajeno); then
    echo "ide: NO levanto el estudio: $otro. Hay otro estudio en marcha que no es el de este proyecto:" \
      "páralo y vuelve a lanzar ide (para abrir solo las apps, --solo-apps)" >&2
    exit 1
  fi
  echo "ide: levanto el estudio (nix run .#dev) en segundo plano; su registro, en $d_ide/dev.log" >&2
  setsid "$ESTUDIO_DEV" -t=false > "$datos/dev.log" 2>&1 < /dev/null &
fi

# Las apps gráficas, sin duplicar: si su PID guardado sigue vivo y es el mismo programa, no se abre otra.
esc=""
if [ -n "$elegidas" ]; then
  if esc=$(escritorio_apps); then echo "ide: las apps gráficas, al escritorio $esc (ESTUDIO_APPS_ESCRITORIO=N o no)" >&2
  else esc=""; fi
fi
for a in $elegidas; do
  pidf="$datos/$a.pid"
  if [ -f "$pidf" ] && pid=$(cat "$pidf") && [ -d "/proc/$pid" ] &&
     grep -q "$(app_programa "$a")" "/proc/$pid/cmdline" 2>/dev/null; then
    echo "ide: $a ya está abierta (PID $pid)" >&2; continue
  fi
  # En su propia sesión (setsid): sobrevive a la terminal que lanzó ide.
  setsid "$ESTUDIO_IDE_BIN" abre "$a" > "$datos/$a.log" 2>&1 < /dev/null &
  echo $! > "$pidf"
  setsid "$ESTUDIO_IDE_BIN" coloca "$!" "$a" "$esc" > "$datos/$a.coloca.log" 2>&1 < /dev/null &
  echo "ide: abro $a (registro en $d_ide/$a.log)" >&2
done
[ "$solo_apps" = si ] && exit 0

kdlf="$datos/estudio.kdl"
genera_layout "$cancion" no > "$kdlf"
if [ -n "${ZELLIJ:-}" ]; then
  exec zellij action new-tab --layout "$kdlf" --name estudio
fi
sesion=$(basename "$raiz"); sesion="estudio-${sesion//[^a-zA-Z0-9_-]/-}${ESTUDIO_SUFIJO:-}"
case $(zj list-sessions -n 2>/dev/null | que_sesion "$sesion") in
  engancha) exec_zj() { zj attach "$sesion"; } ;;
  borra-y-crea)
    echo "ide: la sesión $sesion estaba muerta: la borro y la creo de nuevo (resucitada, los panes no arrancan)" >&2
    zj delete-session "$sesion" >/dev/null 2>&1
    exec_zj() { zj -n "$kdlf" -s "$sesion"; } ;;
  *) exec_zj() { zj -n "$kdlf" -s "$sesion"; } ;;
esac
exec_zj

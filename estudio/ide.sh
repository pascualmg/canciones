#!/usr/bin/env bash
# ide.sh: el estudio entero en una orden («nix run .#ide»). Lo lanza Nix en la raíz del proyecto.
#
#   ide [CANCION]               zellij con el layout del estudio (estudio/ide.kdl) y, además, las apps gráficas:
#                               qpwgraph (cables), ebumeter (loudness EBU R128), projectM (visualizador), audacity
#                               (muestras) y Carla con el rack a la vista. --full es lo mismo
#   ide --terminal [CANCION]    solo zellij: el agente o la shell, el editor con la canción, el panel y cava
#   ide ... --sin X[,Y]         sin esas apps gráficas (qpwgraph, medidor, projectm, muestras, carla)
#   ide ... --comprobar         sin abrir nada: el layout es válido (zellij lo arranca en seco, con los panes en
#                               pausa), cada programa de los panes y de las apps sale del flake y las apps arrancan
#                               (--version o --help, sin pantalla). Sale con 1 si algo falla
#   ide herramientas [--comprobar]   las herramientas del estudio: de terminal y gráficas, de dónde salen y si arrancan
#   ide pane NOMBRE [ARGS]      lo que corre cada pane (lo usa el layout); ide abre APP, una app (la usa ide)
#
# Si «nix run .#dev» no está levantado, lo levanta en segundo plano (registro en .data/ide/dev.log). Dentro de zellij
# abre una pestaña nueva; fuera, una sesión «estudio-<proyecto>» (o se engancha a ella si ya existe). Las apps
# gráficas no se duplican: cada una guarda su PID en .data/ide/ y, si sigue viva, no se vuelve a abrir.
#
# ESTUDIO_AGENTE: lo que corre en el pane de la izquierda (por ejemplo «claude --agent compositor»); por defecto, una
# shell fish sin configuración. Nix pone ESTUDIO_IDE_PATH (los bin del flake: lo único que usan los panes y las apps),
# ESTUDIO_EDITOR, ESTUDIO_DEV, ESTUDIO_RACK_BIN, ESTUDIO_IDE_KDL, ESTUDIO_ZELLIJ_CONF y ESTUDIO_CAVA_CONF.
set -uo pipefail
: "${ESTUDIO_IDE_PATH:?se lanza con nix run .#ide}" "${ESTUDIO_IDE_KDL:?se lanza con nix run .#ide}"
: "${ESTUDIO_IDE_BIN:?se lanza con nix run .#ide}"

raiz=$PWD
datos="$raiz/.data/ide"
sock=.data/process-compose.sock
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
    *) exec "$(app_programa "$1")" ;;
  esac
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
  for nombre in agente editor panel cava; do
    case "$nombre" in
      agente) p=fish ;; editor) p="" ;; panel) p=process-compose ;; cava) p=cava ;;
    esac
    if [ -n "$p" ]; then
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
  n=$(grep -cE '^ *args "pane" "(agente|editor|panel|cava)"' "$datos/comprobar.dump" 2>/dev/null)
  if [ "${n:-0}" -ge 4 ]; then
    echo "ide: layout válido: zellij lo arranca con $n panes (agente, editor, panel y cava)"
  else
    echo "ide: el layout no tiene sus 4 panes «ide pane NOMBRE» (tiene ${n:-0}):"
    grep -E 'command=|args' "$datos/comprobar.dump" 2>/dev/null | head -12
    sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' "$salida" | tr -cd '[:print:]\n' | grep -v '^\s*$' | head -12
    return 1
  fi
  return $mal
}

levantado() { [ -S "$sock" ] && process-compose process list -U -u "$sock" >/dev/null 2>&1; }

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
        if [ -n "${1:-}" ]; then exec "$ESTUDIO_EDITOR" -nw "$1"; fi
        exec "$ESTUDIO_EDITOR" -nw ;;
      panel)
        until levantado; do echo "ide: esperando al estudio (nix run .#dev)…"; sleep 2; done
        exec process-compose attach -U -u "$sock" ;;
      cava) exec cava -p "$ESTUDIO_CAVA_CONF" ;;
      *) echo "ide: pane $nombre no existe" >&2; exit 2 ;;
    esac ;;
  abre) app_abre "${2:-}" ;;
  herramientas)
    if [ "${2:-}" = --comprobar ]; then comprueba_herramientas; exit; fi
    echo "De terminal (también en los panes de nix run .#ide): $terminal"
    echo "Gráficas (también en nix develop): $graficas"
    echo "De dónde sale cada una y si arranca: nix run .#herramientas -- --comprobar"
    exit 0 ;;
esac

modo=completo comprobar=no cancion="" sin=""
while [ $# -gt 0 ]; do
  case "$1" in
    --terminal) modo=terminal ;;
    --full) modo=completo ;;
    --comprobar) comprobar=si ;;
    --sin) shift; sin=",${1:-},"; ;;
    --sin=*) sin=",${1#--sin=}," ;;
    -h|--help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "ide: no conozco $1 (uso: nix run .#ide -- [--terminal] [--sin X,Y] [--comprobar] [CANCION])" >&2; exit 2 ;;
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
  done
  [ "$modo" = terminal ] && echo "ide: modo terminal: sin apps gráficas"
  [ "$mal" -eq 0 ] && echo "ide: comprobado (modo $modo)"
  exit $mal
fi

# El estudio: si no está levantado, en segundo plano (sin terminal, process-compose va sin TUI).
if ! levantado; then
  echo "ide: levanto el estudio (nix run .#dev) en segundo plano; su registro, en .data/ide/dev.log" >&2
  setsid "$ESTUDIO_DEV" -t=false > "$datos/dev.log" 2>&1 < /dev/null &
fi

# Las apps gráficas, sin duplicar: si su PID guardado sigue vivo y es el mismo programa, no se abre otra.
for a in $elegidas; do
  pidf="$datos/$a.pid"
  if [ -f "$pidf" ] && pid=$(cat "$pidf") && [ -d "/proc/$pid" ] &&
     grep -q "$(app_programa "$a")" "/proc/$pid/cmdline" 2>/dev/null; then
    echo "ide: $a ya está abierta (PID $pid)" >&2; continue
  fi
  # En su propia sesión (setsid): sobrevive a la terminal que lanzó ide.
  setsid "$ESTUDIO_IDE_BIN" abre "$a" > "$datos/$a.log" 2>&1 < /dev/null &
  echo $! > "$pidf"
  echo "ide: abro $a (registro en .data/ide/$a.log)" >&2
done

kdlf="$datos/estudio.kdl"
genera_layout "$cancion" no > "$kdlf"
if [ -n "${ZELLIJ:-}" ]; then
  exec zellij action new-tab --layout "$kdlf" --name estudio
fi
sesion=$(basename "$raiz"); sesion="estudio-${sesion//[^a-zA-Z0-9_-]/-}"
if zj list-sessions -n -s 2>/dev/null | grep -qxF "$sesion"; then
  exec_zj() { zj attach "$sesion"; }
else
  exec_zj() { zj -n "$kdlf" -s "$sesion"; }
fi
exec_zj

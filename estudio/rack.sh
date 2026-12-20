#!/usr/bin/env bash
# rack.sh ORDEN: el rack del estudio (Carla con las capas de Surge XT y la mezcla, por JACK).
#
#   carla        arranca Carla sin ventana con rack/rack.carxp (un proyecto puede tener el suyo: rack.carxp en la raíz) y
#                deja a Surge XT los patches de instrumentos como programas MIDI (Program Change 0, 1, 2…)
#   cables       hace los cables de rack/cables y los mantiene (si algo se reinicia, los vuelve a hacer); al conectar
#                una capa, le manda su patch de arranque por SuperDirt
#   gm           FluidSynth con el banco General MIDI (FluidR3_GM) por JACK, sin enchufarse solo: cada capa «gm» de
#                instrumentos, en su canal con su programa (lo enchufa cables: midi:gm y gm:left/right a la mezcla)
#   ver          la ventana de Carla con el rack que está sonando (carla-control, por OSC)
#   estereo      de una lista de puertos de altavoces (por la entrada), el izquierdo y el derecho
#   probar PATCH un patch de Surge XT («Categoria/Patch») a prueba, aparte del rack: un arpegio y un acorde por el
#                altavoz de siempre (surge-xt-cli por el ALSA de PipeWire, nunca una tarjeta a pelo)
#   comprobar    sin arrancar nada: que cada plugin del rack existe, que cada patch de instrumentos existe, que cada
#                capa gm tiene su programa en el banco GM y que cada cable apunta a un plugin del rack; dice las capas,
#                sus patches y los instrumentos del banco GM. Sale con 1 si algo falta
#
# Con ESTUDIO_PLATO=b (estudio/plato.sh), otro estudio al lado del primero: su Carla, su FluidSynth y sus cables, con
# sus nombres de JACK («-b» detrás) y el MIDI del SuperDirt de su plato (por el PID de su sclang), sin tocar los del otro.
# ESTUDIO_AUDIO: pw-jack (por defecto, el JACK de PipeWire) o jack (el que diga el entorno; lo usa test.sh).
# Nix pone ESTUDIO_SURGE_PATCHES (los patches de fábrica), ESTUDIO_SOUNDFONT_GM (el banco GM), ESTUDIO_RACK (rack/ de
# la semilla), ESTUDIO_INSTRUMENTOS (instrumentos de la semilla) y LV2_PATH.
set -uo pipefail
: "${ESTUDIO_SURGE_PATCHES:?se lanza con nix run .#dev}" "${ESTUDIO_RACK:?se lanza con nix run .#dev}"
: "${ESTUDIO_INSTRUMENTOS:?se lanza con nix run .#dev}"

orden="${1:-}"
estado="${ESTUDIO_ESTADO_RACK:-${ESTUDIO_DATA:-$PWD/.data}/rack}"
# El plato (estudio/plato.sh): con dos estudios a la vez, los clientes de JACK de cada uno llevan su sufijo (el plato b,
# «-b»: bajo-b, gm-b, limitador-b, SuperCollider-b); el plato a, sin sufijo.
sufijo="${ESTUDIO_SUFIJO:-}"
sc_jack="${ESTUDIO_SC_JACK:-SuperCollider}"
instrumentos=instrumentos; [ -f "$instrumentos" ] || instrumentos="$ESTUDIO_INSTRUMENTOS"
proyecto=rack.carxp; [ -f "$proyecto" ] || proyecto="$ESTUDIO_RACK/rack.carxp"
cables=cables; [ -f "$cables" ] || cables="$ESTUDIO_RACK/cables"
puerto="${ESTUDIO_PUERTO:-57120}"

conjack() { if [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then pw-jack "$@"; else "$@"; fi; }

# Las capas («NOMBRE<tab>PATCH») y los programas (un patch por línea: primero los de las capas).
capas() { awk '$1 == "capa" { n = $2; $1 = ""; $2 = ""; sub(/^ +/, ""); print n "\t" $0 }' "$instrumentos"; }
# Las capas de General MIDI («NOMBRE<tab>PROGRAMA<tab>CANAL»): por orden, en los canales 0, 1, 2… sin el 9 (la batería).
gms() { awk '$1 == "gm" && NF > 2 { n += 0; c = n < 9 ? n : n + 1; n++; print $2 "\t" $3 "\t" c }' "$instrumentos"; }
# Los instrumentos del banco GM («NNN Nombre», banco 0): FluidSynth sin audio, el comando «inst 1» y fuera.
banco_gm() {
  printf 'inst 1\nquit\n' | timeout 60 fluidsynth -n -q -a file -o audio.file.name=/dev/null "$ESTUDIO_SOUNDFONT_GM" 2>/dev/null |
    sed -n 's/^.*000-\([0-9][0-9][0-9]\) /\1 /p'
}
programas() {
  awk '$1 == "capa" { $1 = ""; $2 = ""; sub(/^ +/, ""); print }' "$instrumentos"
  awk '$1 == "patch" { $1 = ""; sub(/^ +/, ""); print }' "$instrumentos"
}

# De una lista de puertos de altavoces, el izquierdo y el derecho (FL y FR, o 1 y 2), en ese orden; nunca los dos
# primeros sin más: en una tarjeta de más canales, el segundo puede ser el LFE.
estereo() {
  awk '/:playback_(FL|1)$/ && !l { l = $0 } /:playback_(FR|2)$/ && !r { r = $0 }
    END { if (l != "" && r != "") print l "\n" r }'
}

case "$orden" in
  estereo) estereo ;;
  comprobar)
    mal=0
    echo "rack: instrumentos de $instrumentos"
    i=0
    while IFS=$'\t' read -r capa patch; do
      if [ -f "$ESTUDIO_SURGE_PATCHES/$patch.fxp" ]; then
        printf 'rack: capa %s (s "%s", o s "surge" # midichan %s): %s\n' "$capa" "$capa" "$i" "$patch"
      else
        echo "rack: capa $capa: el patch «$patch» no existe en Surge XT"; mal=1
      fi
      i=$((i + 1))
    done < <(capas)
    n=0
    while read -r patch; do
      if [ -f "$ESTUDIO_SURGE_PATCHES/$patch.fxp" ]; then echo "rack: progNum $n: $patch"
      else echo "rack: progNum $n: el patch «$patch» no existe en Surge XT"; mal=1; fi
      n=$((n + 1))
    done < <(programas)
    if [ -n "$(gms)" ]; then
      banco=$(banco_gm)
      if [ -z "$banco" ]; then
        echo "rack: el banco GM no se lee ($ESTUDIO_SOUNDFONT_GM)"; mal=1
      fi
      while IFS=$'\t' read -r capa prog canal; do
        n=$(awk -v p="$prog" '$1 + 0 == p + 0 && p ~ /^[0-9]+$/ { $1 = ""; sub(/^ /, ""); print; exit }' <<< "$banco")
        if [ -n "$n" ]; then
          printf 'rack: capa gm %s (s "%s", canal MIDI %s): programa %s, %s\n' "$capa" "$capa" "$canal" "$prog" "$n"
        else
          echo "rack: capa gm $capa: el programa «$prog» no está en el banco GM (0-127)"; mal=1
        fi
      done < <(gms)
      awk '{ print "rack: banco GM: " $0 }' <<< "$banco"
    fi
    nombres=$(grep -o '<Name>[^<]*</Name>' "$proyecto" | sed 's/<[^>]*>//g')
    hay=$(lv2ls 2>/dev/null)
    while read -r uri; do
      if grep -qxF "$uri" <<< "$hay"; then
        echo "rack: plugin $uri"
      else
        echo "rack: el plugin $uri no está (LV2_PATH)"; mal=1
      fi
    done < <(grep -o '<URI>[^<]*</URI>' "$proyecto" | sed 's/<[^>]*>//g' | sort -u)
    while IFS= read -r linea; do
      for lado in "${linea%% -> *}" "${linea##* -> }"; do
        cliente="${lado%%:*}"
        case "$cliente" in midi | salida | SuperCollider | gm) continue ;; esac
        grep -qxF "$cliente" <<< "$nombres" || { echo "rack: el cable «$linea» nombra «$cliente», que no está en el rack"; mal=1; }
      done
    done < <(grep -v '^\s*\(#\|$\)' "$cables")
    capasRack=$(capas | cut -f1)
    for c in $capasRack; do grep -qxF "$c" <<< "$nombres" || { echo "rack: la capa $c no está en el rack"; mal=1; }; done
    [ "$mal" -eq 0 ] && echo "rack: comprobado ($(grep -c '<Plugin>' "$proyecto") plugins, $(grep -cv '^\s*\(#\|$\)' "$cables") cables)"
    exit "$mal"
    ;;

  carla)
    casa="$estado/casa"
    rm -rf "$casa/.Surge XT/Patches/MIDI Programs"
    mkdir -p "$casa/.config/falkTX" "$casa/.Surge XT/Patches/MIDI Programs"
    # Los programas MIDI de Surge XT: lo que hay en «MIDI Programs», por orden de nombre.
    n=0
    while read -r patch; do
      cp "$ESTUDIO_SURGE_PATCHES/$patch.fxp" "$casa/.Surge XT/Patches/MIDI Programs/$(printf '%03d' "$n") ${patch##*/}.fxp"
      n=$((n + 1))
    done < <(programas)
    cat > "$casa/.config/falkTX/Carla2.conf" <<CONF
[Engine]
AudioDriver=JACK
ProcessMode=1
TransportMode=0

[OSC]
Enabled=true
TCPEnabled=true
TCPNumber=${ESTUDIO_PUERTO_RACK:-22752}
TCPRandom=false
UDPEnabled=true
UDPNumber=${ESTUDIO_PUERTO_RACK:-22752}
UDPRandom=false
CONF
    # Otro plato: una copia del proyecto con su sufijo en cada plugin (cada plugin es un cliente de JACK con su nombre).
    if [ -n "$sufijo" ]; then
      mkdir -p "$estado"
      sed "s|<Name>\([^<]*\)</Name>|<Name>\1$sufijo</Name>|" "$proyecto" > "$estado/rack.carxp"
      proyecto="$estado/rack.carxp"
    fi
    echo "rack: Carla con $proyecto ($(grep -c '<Plugin>' "$proyecto") plugins; nix run .#rack para verlo)"
    export HOME="$casa" XDG_CONFIG_HOME="$casa/.config" XDG_DATA_HOME="$casa/.local/share" QT_QPA_PLATFORM=offscreen
    # El cliente de JACK de Carla, también con el sufijo: si «Carla» ya está (el del otro plato), JACK le da «Carla-01» y
    # Carla pone entonces «Carla.01/» delante del nombre de cada plugin, y los cables no los encuentran.
    export CARLA_CLIENT_NAME="Carla$sufijo"
    proyecto="$(cd "$(dirname "$proyecto")" && pwd)/$(basename "$proyecto")"
    conjack carla --no-gui "$proyecto"
    ;;

  gm)
    # Los programas de cada capa, al arrancar (-f: después de cargar el banco); la entrada, una fifo propia que no se
    # cierra (sin ella, FluidSynth sin terminal se acaba al momento) y por la que se le pueden mandar órdenes.
    mkdir -p "$estado"
    gms | awk -F'\t' '{ print "prog " $3 " " $2 }' > "$estado/gm.cfg"
    rm -f "$estado/gm.in"; mkfifo "$estado/gm.in"
    echo "rack: General MIDI (FluidSynth, FluidR3_GM): $(gms | awk -F'\t' '{ printf "%s%s (programa %s)", (NR > 1 ? ", " : ""), $1, $2 }')"
    conjack fluidsynth -a jack -m jack -o "audio.jack.id=gm$sufijo" -o "midi.jack.id=gm$sufijo" -o audio.jack.autoconnect=0 \
      -R 0 -C 0 -g "${ESTUDIO_GM_GANANCIA:-1.0}" ${ESTUDIO_GM_TRAZA:+-v} -f "$estado/gm.cfg" "$ESTUDIO_SOUNDFONT_GM" 0<>"$estado/gm.in"
    ;;

  cables)
    # Un nombre de la tabla, al puerto de JACK de verdad.
    puertos() { conjack jack_lsp 2>/dev/null; }
    # Los clientes de la tabla que son de este plato (el rack, FluidSynth y SuperDirt): con el sufijo del plato.
    propios=$( { grep -o '<Name>[^<]*</Name>' "$proyecto" | sed 's/<[^>]*>//g'; echo gm; } )
    nombre() {
      local c=${1%%:*}
      if [ "$c" = SuperCollider ]; then echo "$sc_jack:${1#*:}"
      elif grep -qxF "$c" <<< "$propios"; then echo "$c$sufijo:${1#*:}"
      else echo "$1"; fi
    }
    # El cliente MIDI de ALSA del SuperDirt de este plato: se llama siempre «SuperCollider» (con dos estudios, hay
    # dos), así que se busca por el PID de su sclang (lo apunta superdirt.sh).
    pidf="${ESTUDIO_ESTADO:-${ESTUDIO_DATA:-$PWD/.data}/supercollider}/sclang.pid"
    cliente_alsa() {
      local pid
      pid=$(cat "$pidf" 2>/dev/null) && [ -n "$pid" ] || return 1
      aconnect -l 2>/dev/null | sed -n "s/^client \([0-9]*\): 'SuperCollider' \[.*pid=${pid}[],].*/\1/p" | head -1
    }
    # Su puerto outN en JACK. Con un JACK de verdad y a2jmidid: «a2j:SuperCollider [CLIENTE] (capture): outN». Con
    # PipeWire, el puente de MIDI lo llama «…:SuperCollider:outN (capture)» y, si ya hay otro igual (el del otro plato),
    # con «-SERIE» detrás (la object.serial del puerto): se busca en pw-dump el puerto de ALSA de ese cliente.
    declare -A midi_cache=()
    midi_de() {
      local n=$1 cid p s nombre_pw
      [ -n "${midi_cache[$n]:-}" ] && grep -qxF "${midi_cache[$n]}" <<< "$todos" && { echo "${midi_cache[$n]}"; return; }
      cid=$(cliente_alsa) && [ -n "$cid" ] || return 0
      p=$(grep -E "\[$cid\] \(capture\): out$n$" <<< "$todos" | head -1)
      if [ -z "$p" ] && [ "${ESTUDIO_AUDIO:-pw-jack}" = pw-jack ]; then
        while IFS=$'\t' read -r nombre_pw s; do
          case "$nombre_pw" in *":out$n (capture)") ;; *) continue ;; esac
          p=$(grep -F -e ":$nombre_pw-$s" <<< "$todos" | grep -m1 -E -- "-$s$")
          [ -n "$p" ] || p=$(awk -v s=":$nombre_pw" 'substr($0, length($0) - length(s) + 1) == s { print; exit }' <<< "$todos")
        done < <(pw-dump 2>/dev/null | jq -r --arg c "alsa:seq:default:client_$cid:capture_" '.[]
          | select(.type == "PipeWire:Interface:Port") | .info.props
          | select((."object.path" // "") | startswith($c)) | "\(."port.name")\t\(."object.serial")"')
      fi
      [ -z "$p" ] || midi_cache[$n]=$p
      echo "$p"
    }
    resuelve() {
      case "$1" in
        midi:gm) resuelve "midi:out$capasN" ;;
        midi:out*) midi_de "${1#midi:out}" ;;
        salida:*) sed -n "${1#salida:}p" <<< "$salidas" ;;
        *) grep -xF "$(nombre "$1")" <<< "$todos" ;;
      esac
    }
    capasN=$(capas | wc -l)
    avisado=
    while true; do
      todos=$(puertos)
      if [ -n "${ESTUDIO_SALIDA:-}" ]; then
        salidas=$(grep -E "$ESTUDIO_SALIDA" <<< "$todos" | head -2)
      else
        desc=$(pactl -f json list sinks 2>/dev/null | jq -r --arg d "$(pactl get-default-sink 2>/dev/null)" \
          '.[] | select(.name == $d) | .description' 2>/dev/null)
        salidas=$(grep -F "$desc:playback_" <<< "$todos" | estereo)
        [ -n "$desc" ] && [ -n "$salidas" ] || salidas=$(conjack jack_lsp -p 2>/dev/null |
          awk '/^[^ \t]/ { p = $0 } /properties:.*input.*physical/ { print p }' | grep -v -i midi | estereo)
      fi
      conectados=$(conjack jack_lsp -c 2>/dev/null | awk '/^[^ \t]/ { p = $0; next } { sub(/^[ \t]+/, ""); print p "\t" $0 }')
      faltan=0
      nuevos=()
      # Por origen: si están todos sus destinos, se conectan y se quitan los cables a altavoces que no son de la tabla.
      while IFS= read -r origen; do
        o=$(resuelve "$origen")
        destinos=()
        completo=1
        while IFS= read -r d; do
          r=$(resuelve "$d")
          if [ -n "$o" ] && [ -n "$r" ]; then destinos+=("$r"); else completo=0; fi
        done < <(grep -v '^\s*\(#\|$\)' "$cables" | awk -F' -> ' -v o="$origen" '$1 == o { print $2 }')
        if [ "$completo" -eq 0 ]; then faltan=$((faltan + 1)); continue; fi
        for r in "${destinos[@]}"; do
          if ! grep -qxF "$o"$'\t'"$r" <<< "$conectados"; then
            conjack jack_connect "$o" "$r" >/dev/null 2>&1 && nuevos+=("$origen")
          fi
        done
        # Solo los que van a una salida de altavoces (lo que enchufa solo SuperCollider al arrancar): los demás son de
        # alguien (un grabador, un medidor) y se quedan.
        while IFS=$'\t' read -r a b; do
          [ "$a" = "$o" ] || continue
          case "$b" in *:playback_*) ;; *) continue ;; esac
          printf '%s\n' "${destinos[@]}" | grep -qxF "$b" || conjack jack_disconnect "$a" "$b" >/dev/null 2>&1
        done <<< "$conectados"
      done < <(grep -v '^\s*\(#\|$\)' "$cables" | awk -F' -> ' '{ print $1 }' | awk '!visto[$0]++')
      # Las entradas de SuperDirt, siempre desenchufadas (salvo un cable de la tabla): con PipeWire, el gestor de sesión
      # le enchufa el monitor de los altavoces, y el audio del escritorio (avisos, una llamada) entraría en SuperDirt y
      # de ahí a una grabación o al directo.
      while IFS=$'\t' read -r a b; do
        case "$b" in "$sc_jack":in_*) ;; *) continue ;; esac
        grep -v '^\s*\(#\|$\)' "$cables" | grep -qxF "$a -> $b" && continue
        conjack jack_disconnect "$a" "$b" >/dev/null 2>&1 && echo "rack: desenchufo una entrada de SuperDirt: $a -> $b"
      done <<< "$conectados"
      # Una capa recién conectada: su patch de arranque (Program Change N por su puerto, desde SuperDirt).
      for o in "${nuevos[@]}"; do
        case "$o" in
          midi:out*)
            n=${o#midi:out}
            [ "$n" -lt "$capasN" ] || continue
            sleep 0.5
            oscsend 127.0.0.1 "$puerto" /estudio/programa ii "$n" "$n" 2>/dev/null &&
              echo "rack: capa $(capas | sed -n "$((n + 1))p" | cut -f1): patch $(capas | sed -n "$((n + 1))p" | cut -f2)" ;;
        esac
      done
      if [ "$faltan" -eq 0 ] && [ -z "$avisado" ]; then
        echo "rack: cables listos ($(grep -cv '^\s*\(#\|$\)' "$cables"))"; avisado=1
      elif [ "$faltan" -gt 0 ] && [ -n "$avisado" ]; then
        echo "rack: faltan puertos ($faltan orígenes): esperando"; avisado=
      fi
      sleep "${ESTUDIO_CABLES_CADA:-2}"
    done
    ;;

  probar)
    # Un patch de Surge XT a prueba, sin tocar el rack: un Surge XT aparte (surge-xt-cli) con ese patch, que toca una
    # frase corta (un arpegio y un acorde, por OSC) por el altavoz de PipeWire de siempre, sin la mezcla del rack.
    patch="${2:-}"
    [ -n "$patch" ] || { echo "uso: nix run .#rack -- --probar \"Categoria/Patch\" (los de fábrica de Surge XT)" >&2; exit 2; }
    fxp="$ESTUDIO_SURGE_PATCHES/${patch%.fxp}.fxp"
    if [ ! -f "$fxp" ]; then
      # Los parecidos: los que llevan el nombre; si no hay, los que llevan su primera palabra; si no, los de su categoría.
      nombre=${patch##*/}
      todos_patches=$(cd "$ESTUDIO_SURGE_PATCHES" && find . -name '*.fxp' | sed 's|^\./||; s|\.fxp$||' | sort)
      parecidos=$(grep -iF -- "$nombre" <<< "$todos_patches" ||
        grep -iF -- "/${nombre%% *}" <<< "$todos_patches" ||
        grep -iF -- "${patch%%/*}/" <<< "$todos_patches")
      echo "rack: el patch «$patch» no existe en Surge XT. ¿Alguno de estos?" >&2
      head -n 10 <<< "$parecidos" >&2
      exit 2
    fi
    : "${ESTUDIO_SURGE_CLI:?se lanza con nix run .#rack}" "${ESTUDIO_ALSA_PIPEWIRE:?se lanza con nix run .#rack}"
    datos="$estado/probar"
    mkdir -p "$datos/casa"
    # Un ALSA con un solo dispositivo, el de PipeWire: surge-xt-cli solo sabe de ALSA y así no ve (ni abre) ninguna
    # tarjeta; el sonido va por PipeWire, que lo lleva al altavoz por defecto.
    cat > "$datos/asound.conf" <<ALSA
pcm_type.pipewire { lib "$ESTUDIO_ALSA_PIPEWIRE/libasound_module_pcm_pipewire.so" }
ctl_type.pipewire { lib "$ESTUDIO_ALSA_PIPEWIRE/libasound_module_ctl_pipewire.so" }
pcm.!default { type pipewire hint { show on description "PipeWire" } }
ctl.!default { type pipewire }
ALSA
    osc=$(( ${ESTUDIO_PUERTO_RACK:-22752} + 3 ))
    HOME="$datos/casa" ALSA_CONFIG_PATH="$datos/asound.conf" "$ESTUDIO_SURGE_CLI" --audio-interface=0.0 \
      --sample-rate=48000 --osc-in-port="$osc" --no-stdin --init-patch="$fxp" >"$datos/surge.log" 2>&1 &
    surge=$!
    # shellcheck disable=SC2329
    para() { kill "$surge" 2>/dev/null; wait "$surge" 2>/dev/null; }
    trap para EXIT
    for _ in $(seq 200); do
      grep -q "Starting OSC input" "$datos/surge.log" && break
      kill -0 "$surge" 2>/dev/null || break
      sleep 0.1
    done
    if ! grep -q "Starting OSC input" "$datos/surge.log"; then
      echo "rack: Surge XT no arranca:" >&2; tail -n 5 "$datos/surge.log" >&2; exit 1
    fi
    grep -qF "Loaded patch        : $fxp" "$datos/surge.log" ||
      { echo "rack: Surge XT no ha cargado $patch:" >&2; tail -n 5 "$datos/surge.log" >&2; exit 1; }
    echo "rack: suena «${patch%.fxp}» (Surge XT, sin el rack): un arpegio y un acorde"
    sleep 0.5
    nota() { oscsend 127.0.0.1 "$osc" /mnote ff "$1" "$2"; }
    for n in 60 64 67 72 67 64; do nota "$n" 100; sleep 0.25; nota "$n" 0; done
    for n in 48 60 64 67; do nota "$n" 90; done
    sleep 1.5
    for n in 48 60 64 67; do nota "$n" 0; done
    sleep 1
    ;;

  ver)
    exec carla-control "osc.tcp://127.0.0.1:${ESTUDIO_PUERTO_RACK:-22752}/Carla"
    ;;

  *)
    echo "uso: rack.sh carla|cables|ver|comprobar|probar PATCH" >&2
    exit 2
    ;;
esac

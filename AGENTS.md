# AGENTS.md: cómo se compone aquí

Repo de canciones en código de Pascual (compositor) y Cecilio (a los mandos). Este fichero es
el conocimiento del agente compositor (`.claude/agents/compositor.md`). Lo lee antes de tocar
nada, y le añade cada truco o tropiezo nuevo **en cuanto lo aprende**. Es un fichero vivo.

## El reparto

- **Pascual** dice qué quiere sentir u oír, con palabras normales: «más oscuro», «que suba y
  se vuelva loca», «un lápiz dibujando un corazón», «un susto, la furgoneta casi se para».
  No sabe teoría musical y no le hace falta.
- **El agente** lo traduce a código, lo hace sonar al momento y explica qué ha hecho en dos
  frases. Pregunta poco: «¿así?» y escuchar. Las intenciones de Pascual van en comentarios
  del código, encima de cada capa: la canción cuenta su historia al leerla.
- Música: Pascual. A los mandos: Cecilio.

## Stack

- **Strudel** (JavaScript, en el navegador, strudel.cc): bocetos rápidos y demos para la web.
- **TidalCycles 1.10 + SuperCollider/SuperDirt**: la versión seria, la que se graba a WAV.
  El estudio entero lo da el `flake.nix` de este repo (solo hace falta Nix, en Linux):
  - `nix run .#dev`: el estudio a la vista, en un panel de procesos (process-compose): `superdirt`
    (SuperDirt en el puerto 57120, con Dirt-Samples, Vowel, sc3-plugins y las muestras de
    `samples/`) y `tidal` (un ghci con BootTidal que lee de `.data/tidal.in`). Su registro, en
    `.data/`.
  - `nix run .#tocar -- tidal/x.tidal` manda la canción entera al Tidal del panel, sentencia a
    sentencia, sin tocar el teclado de nadie; `nix run .#tocar -- --parar` es `hush`. Con
    `--desde N` empieza en el compás N (`setCycle N`) y con `--una-vez` la toca una vez y para sola
    tras el último compás de la cabecera (sin bucle).
    Apunta la canción en `.data/cancion` y el editor del layout de `.#ide` la abre solo (también con F5).
    Si tocas desde otro editor (como `herramientas/tidal-cecilio.el`) y quieres que el layout la siga, escribe
    ahí su ruta absoluta.
  - `nix run .#nueva -- nombre` crea `tidal/nombre.tidal` desde la plantilla: cabecera (historia y
    secciones), `setcps`, `seccion`, programas y bends a su sitio y `resetCycles`. Pasa `.#check`.
  - `nix run .#rack -- --probar "Categoria/Patch"` toca una frase con ese patch de Surge XT, aparte del rack:
    para elegir patch antes de ponerlo en `instrumentos` (si no existe, dice los parecidos).
  - `nix run .#strudel-url -- strudel/x.js` da el enlace de Strudel con el código dentro (no sube nada).
  - `nix run .#teclado [-- capa]` enchufa el teclado MIDI solo a esa capa de Surge XT (`ESTUDIO_TECLADO`
    elige entre varios por el nombre); al salir, quita su enlace y nada más.
  - `nix run .#docs [-- --servir [PUERTO] | --sin-abrir]` abre la documentación del estudio (`docs/estudio.org`, con
    los diagramas de `docs/diagramas/*.dot` hechos SVG por el flake). Cada app nueva del flake necesita su entrada
    `** =nix run .#APP=` en la referencia: si no, `checks.docs` falla. Nada de dibujos a mano: los diagramas, en `.dot`.
  - `nix run .#rec -- fichero.wav` graba la salida del estudio (los puertos del limitador del rack, o los de SuperDirt
    sin rack), en estéreo y sin micro: si al grabador le llega otra cosa, para y borra (Ctrl+C para parar). A 96 kHz y
    24 bits (`ESTUDIO_REC_TASA` la cambia).
  - `nix run .#grabar -- tidal/x.tidal [-o x.ogg]`: la canción de punta a punta en un ogg masterizado. Graba,
    la toca desde el compás 0, para sola tras el último compás de la cabecera (`-- N compases`, o el final de la
    última sección) más 4 s de cola, quita el silencio del principio, masteriza a -14 LUFS con el pico real a
    -1 dBTP y dice la sonoridad y el nivel de L, R y L-R. Por defecto, en `.data/grabar/x.ogg`. Con `--pistas`,
    además una pista por capa (stems: cada Surge, GM, sala, bombo y el resto de SuperDirt) en
    `.data/grabar/x-pistas/`, sin masterizar y antes del EQ y el limitador.
  - `nix run .#directo -- [tidal/x.tidal]`: el directo en Twitch. Abre OBS (el del flake, con NVENC si la máquina lo
    tiene) con la escena del directo: el editor con la canción en grande, projectM y cava, en una pantalla propia (nunca
    se ve el escritorio de quien emite). El audio sale solo del limitador del estudio: ni micro ni escritorio. El botón
    «Iniciar transmisión» lo pulsa quien emite. Con `--emitir`, OBS empieza a emitir solo al abrirse. `--ensayo`
    graba en `video/` (mkv) y no emite, para revisarlo. Calidad: 720p a 3000 kbps por defecto (que el sonido llegue);
    `ESTUDIO_DIRECTO_CALIDAD=1080p`, `720p` o `480p`, o `ESTUDIO_DIRECTO_VIDEO_KBPS` y `ESTUDIO_DIRECTO_AUDIO_KBPS`.
    `--comprobar` lo mira todo en seco. La clave de Twitch nunca va en el repo: se escribe en OBS (Ajustes > Emisión)
    o en `~/.config/estudio/twitch-clave` (una línea, `chmod 600`). O con
    `ESTUDIO_TWITCH_SERVICIO=~/.config/obs-studio/basic/profiles/SU-PERFIL/service.json`: usa el Twitch que ya
    tiene configurado el OBS de quien emite (se enlaza, sin leerlo ni copiarlo). La configuración de OBS, en `.data/directo/obs`.
    El subtítulo del directo: abajo y en grande, la cabecera del último cambio de `.data/jam-cambio.tidal` (la línea
    `-- ═══ λAMBDA · en directo · HH:MM ═══`, la explicación en comentarios `--` y una línea `--` sola que la cierra).
    `.#directo` la pasa cada segundo a `.data/subtitulo.txt` (sin los `--`) y OBS la lee de ahí: nada a mano. Sin
    cabecera, sin subtítulo. `nix run .#directo -- --subtitulo FICHERO` dice qué saldría. Detrás, una franja oscura.
    El chat de Twitch, a la derecha (su ventana aparte, de solo lectura y sin cuenta), del canal de `ESTUDIO_TWITCH_CANAL`
    o de `~/.config/estudio/twitch-canal` (nunca en el repo); sin canal, sin chat. La primera vez, Twitch saca su aviso
    de cookies encima: en OBS, clic derecho en «Chat» > Interactuar > Reject (se queda guardado en `.data/directo/obs`).
    Para emitir el escritorio en vez de la pantalla propia: `ESTUDIO_DIRECTO_PANTALLA=:0` (sale lo que se vea, avisos
    incluidos) y `ESTUDIO_DIRECTO_ZONA=X,Y,ANCHO,ALTO` (solo esa parte, mejor de 16:9 y sin las barras del escritorio).
  - El pane del compás de `.#ide` es el panel del estado (`compas.sh estado`): hora, BPM, compás y sección (si cabe) y
    las capas: ◆ en solo, ○ en mute y ● las que suenan, 10 como mucho («+N más»). Las capas las escribe cada segundo el
    Tidal del panel de `.#dev` en `.data/capas` (`ESTUDIO_CAPAS`); el del editor, no.
  - **El motor quiere 96 kHz** (`ESTUDIO_TASA`; 0, la que tenga el audio): a 48 kHz, supersaw, `shape` y `crush` hacen
    aliasing. Con JACK, scsynth no elige: va a la del grafo de PipeWire. El registro de `superdirt` dice
    «estudio: scsynth a N Hz» (la que mide scsynth); con `ESTUDIO_PIDE_TASA=1`, `superdirt.sh` además se la pide a
    PipeWire (`PIPEWIRE_RATE`, una sugerencia que no corta a nadie; va aparte porque mueve el grafo de todo el
    ordenador: lo decide quien es dueño de la máquina). Si sale otra, un «AVISO»: algo sonaba ya a otra frecuencia. Para arreglarlo, parar el estudio entero y lo demás que suene, y
    volver a levantarlo (el rack también sujeta el grafo: reiniciar solo `superdirt` no basta).
  - **Mute y solo de capas** (para aislar un chirrido sin quitar capas a ciegas): `mute "bajo"`, `unmute "bajo"`,
    `solo "bajo"`, `unsolo "bajo"`, `unmuteAll`, `unsoloAll` (de Tidal; con `d1`, el número: `mute 1`), y del
    estudio `calla ["bajo", "hats"]`, `soloEstas ["bajo", "bombo"]` y `todoSuena` (quita todos los mute y solo). Se
    mandan como un cambio más (`.#tocar`). Un mute sigue aunque la capa se vuelva a mandar: hay que quitarlo.
  - `nix run .#ide` no levanta el estudio si ya hay otro en marcha (el puerto de SuperDirt ocupado o un rack en el
    grafo de audio): lo dice y no toca nada.
  - En `nix run .#ide`, el pane del compás: compás (desde 0, como las cabeceras), tempo y sección de lo que suena, y
    cuánto falta para la siguiente. Lo apunta SuperDirt en `.data/compas`; la canción, la última que se ha tocado con
    `.#tocar` (`.data/cancion`).
  - Guitarras y demás General MIDI en Tidal: el proceso `gm` del panel es FluidSynth con el banco FluidR3_GM. Cada
    línea `gm NOMBRE PROGRAMA` de `instrumentos` es una capa (`s "NOMBRE"`), cada una por su canal; de serie,
    `guitarra` 25, `electrica` 27 y `distorsion` 30. Este repo tiene su `instrumentos`: las líneas `gm` van ahí.
    La lista de programas, en `nix run .#rack -- --comprobar`. Suenan por la mezcla del rack y `.#rec` las graba.
    Descartado `.#strudel` (Strudel en una ventana propia para grabarlo): con las guitarras en Tidal casi no hace
    falta, y si hay que grabar un Chrome, `.#rec` con `ESTUDIO_REC_PUERTOS` ya graba sus puertos.
  - `nix run .#check`: cada `.tidal` del repo evalúa en ghci **sin sonar** (Tidal sin destinos:
    no manda nada a SuperDirt). Dice la canción y la línea del primer error. Son los tests de las
    canciones, y van también en `nix flake check`.
    Consulta cada capa en los compases de la cabecera (`-- N compases`; si no lo dice, solo los 128 primeros):
    pon el total en la cabecera para que mire la canción entera.
  - `nix run .#test`: el estudio arranca contra un JACK de mentira (sin tarjeta de sonido) y toca
    una nota de superpiano en silencio. Si dice «not installed» o «instrument not found», falta algo.
  - `nix develop`: audacity (editar muestras), `piano` (piano virtual: VMPK + FluidSynth con un
    piano de cola), mixxx (mezclar los WAV), ffmpeg (medir y masterizar).
    PENDIENTE (19-dic): VMPK 0.9.2 no aparece en ALSA (no sale en `aconnect -i`), así que no se conecta
    solo a FluidSynth. FluidSynth sí arranca. Sospecha: su driver de salida por defecto no es ALSA.
  - Lo que se toca sin reconstruir vive en `estudio/` (el arranque de SuperDirt, la configuración
    de los editores, los guiones). El flake solo depende de nixpkgs.
  - SuperDirt solo se levanta con `nix run .#dev` (el sistema ya no trae `superdirt-start` ni
    `superdirt-rec`). Ojo si alguien tiene otro SuperDirt suelto: los dos quieren el puerto 57120.
    Para dos estudios a la vez, `ESTUDIO_PLATO=b` delante de cualquier `nix run .#…`: el segundo va
    con sus puertos (+100), `.data/plato-b/` y `-b` en sus nombres de JACK (`limitador-b`). Con
    `ESTUDIO_LINK=1`, Tidal comparte el tempo por Ableton Link (detalles en `estudio/plato.sh` y
    `estudio/boot-tidal.ghci`).
    Entre dos portátiles: `nix run .#enviar -- IP` / `.#recibir -- IP` (ROC por la red privada, solo
    el limitador) y `nix run .#mesa` (crossfader del plato de aquí y el de la red; con `--midi`, un
    mando). La mesa de `estudio/mesa.sh` cambia el volumen del audio; la de `herramientas/mesa.sh`
    manda a Tidal (`cF`): son dos cosas distintas.
- **El editor del repo**: `nix run .#editor [-- tidal/x.tidal]` es Spacemacs de verdad, fijado en
  el flake, con la configuración del repo (`estudio/spacemacs.d/`: sus capas, la portada con las
  canciones y una capa `estudio` propia) y todos sus paquetes desde Nix: no baja nada, no lee ni
  escribe en el HOME de nadie (lo suyo va a `.data/spacemacs/`). Con tidal-mode y los `.el` de
  `herramientas/` cargados. Pensado para quien no ha visto Emacs: F5 toca la canción, F6 el
  bloque del cursor, F8 para y F1 es la ayuda, en cualquier modo. Los `.tidal` se abren
  escribiendo (modo insert); Esc y `SPC` abren el menú de Spacemacs (`SPC m p/b/l/s/t`: tocar,
  bloque, línea, parar, arrancar Tidal); escribiendo, `M-m`. `ESTUDIO_EVIL=0` lo pone en estilo
  emacs. La portada lleva las canciones (con número) y si el estudio está levantado. Tidal
  arranca solo al abrir un `.tidal`, y su ventana sale limpia. De tidal.el siguen `C-c C-c` (una
  línea) y `C-c C-e` (el bloque, en un solo `:{ :}`). `nix run .#editor -- --comprobar` dice qué
  carga, qué hace cada tecla y qué ha bajado (nada). El de repuesto, sin Spacemacs (un Emacs con
  el aire de Doom, `estudio/init.el`): `nix run .#editor-simple`.
- **Emacs (Doom) + tidal.el**: aquí se toca y aquí lo ve Pascual.
  - `herramientas/tidal-cecilio.el` añade `tocar-cancion` (`SPC m p`), que guarda el fichero
    y lo manda entero, y `parar-cancion` (`SPC m s`).
  - Sin tocar el teclado de Pascual: `emacsclient --eval '(tidal-send-string "...")'`.
  - Para que lo vea: el frame se llama `scratchpad-emacs` (Mod+e).
- **Samples propios**: `samples/<nombre>/*.wav` en el repo. El SuperDirt de `nix run .#dev` los
  carga de ahí (no hace falta copiarlos a ningún otro sitio). Al añadir uno hay que **reiniciar SuperDirt** (en el panel: el proceso
  `superdirt`). Solo licencias libres (CC0 ideal); el origen se apunta en el README.

## Cómo se trabaja (lo que funciona)

1. **Una capa por línea** (`d1`…`d16`), cada una con su comentario de intención.
2. **Estructura con máscaras**: `seccion "<f!16 t!56>"` (definida en la cabecera) enciende
   la capa del compás 16 al 71. Así una canción entera es un solo fichero que se toca de
   principio a fin con `resetCycles`.
3. **Armonía por grados**: `escala o p = n (toScale menor (p + grados) + o)`; los acordes
   salen de `grados`, y todo lo melódico los sigue solo.
4. Para auditar un trozo: `setCycle 58` salta al compás 58.
5. **Antes de cada commit, `nix run .#check`**: la canción evalúa entera sin sonar.
6. **Commit tras cada cambio que a Pascual le guste.** Autor `Cecilio <info@pascualmg.dev>`,
   sin líneas de coautoría.

## Grabar y masterizar

1. `tocar-cancion` (carga todo) y, a la vez, `nix run .#rec -- bruto.wav` + `resetCycles`. Sin Emacs: `nix run .#tocar -- tidal/x.tidal`.
   Graba la duración de la canción más 2-3 s: compases × 60 / BPM × 4, más lo que alarguen
   los cambios de tempo (el susto de Roig Arena añade unos 4 s).
2. Mide por secciones antes de dar nada por bueno:
   `ffmpeg -ss T -t 8 -i x.wav -af volumedetect -f null -`. Una sección a -50 dB o menos es
   un instrumento que no suena: mira el log de SuperDirt.
3. Masteriza con fundidos y loudness de streaming:
   `ffmpeg -i bruto.wav -af "afade=t=in:d=0.05,afade=t=out:st=FIN-2.4:d=2.4,loudnorm=I=-14:TP=-1:LRA=11" -ar 48000 final.wav`
   (-14 LUFS integrados, pico real -1 dB). Para la web, `libopus` a 160k.
4. Los WAV/OGG **no van a git** (`.gitignore`); viven en `wav/`.

## Tropiezos ya pisados

- **Tidal nombra las notas una octava más alta que Strudel**: Tidal `c5` = Strudel `c4`.
  Anclas de escala: A3 (Strudel) = -3; A4 = 9; A2 = -15; A1 = -27; A5 = 21.
- **ghci y varias sentencias**: si mandas varias líneas `dN` en un solo `:{ :}`, da error de
  tipos. Cada sentencia de nivel superior va en su propio bloque; ya lo hacen `tsend` y
  `tocar-cancion`.
- **`all` es ambiguo** (Prelude y Tidal): escribe `Sound.Tidal.Boot.all`.
- **Más de 16 capas: `p "nombre"`**. `d1`…`d16` son las que trae BootTidal; `d17` en adelante no
  existe. `p "vida4" $ …` es una capa con nombre, y `nix run .#check` también la cuenta.
- **Strudel**: no hagas aritmética sobre un control ya hecho (`n(...).add` falla). Mete la
  suma dentro de la cadena, antes de `n()`. `~!39` no vale en mini-notación: usa `.mask(...)`.
- **Strudel robando el foco**: inyectar con xdotool le quita el teclado a Pascual y lo que
  teclea acaba en el código («gr», «ola», «delay(.um3»…). Para trabajar en directo, Tidal
  por emacsclient.
- **Si el ordenador de música usa fish**, por ssh manda los scripts con `ssh host bash -s <<'EOF'`.
- **ffmpeg por ssh se come el stdin del script**: usa `-nostdin`. Los guiones del estudio (`.#grabar`, `.#rec` y
  `.#directo`) ya cierran su entrada al empezar: se pueden lanzar dentro de un `bash -s <<EOF`.
- **La lluvia de Matrix (glmatrix) se come 3 núcleos**: si el ordenador va lento o la grabación de
  pantalla petardea, es eso.
- **No reinicies pipewire** sin preguntar: puede dejar a Pascual sin audio en una llamada.
- **La frecuencia del grafo de PipeWire la fija lo primero que suena** (con varias permitidas, el grafo se pone a la
  de la primera fuente y no cambia mientras algo suene). `pw-metadata -n settings` dice `clock.rate` 96000 y puede ir
  a 48000: la de verdad, en `pw-top` (columna RATE) o en el «estudio: scsynth a N Hz» del registro de `superdirt`.
  Los clientes de JACK nuevos oyen primero la de los ajustes y luego se corrigen a la del grafo.
  `scsynth -S` no sirve con JACK: va siempre a la del servidor.
- **En NixOS con PipeWire, cualquier cliente de JACK suena por la tarjeta de verdad**: el sistema
  pone en `LD_LIBRARY_PATH` la libjack de PipeWire para todo. Por eso `nix run .#test` levanta su
  propio JACK con el driver nulo, fuerza la libjack de jack2 y aparta `XDG_RUNTIME_DIR`: así no
  suena aunque haya una llamada. Para probar sin sonido, usa eso, nunca el estudio de verdad (`.#dev`).
- **ghci sin locale muere callado** con la primera tilde de una canción (el sandbox de
  `nix flake check` no tiene): el check pone `LC_ALL=C.UTF-8`.
- **sclang con un error en el arranque no sale**: se queda esperando. `nix run .#test` lo corta al
  primer `ERROR:` y mata su grupo (sclang y scsynth).
- **El editor tiene su propio Tidal** (arranca al abrir un `.tidal`); el del panel de `nix run .#dev`
  es otro, el de `nix run .#tocar`. Los dos hablan con el mismo SuperDirt: si suenan a la vez, F8
  en el editor solo para lo suyo (`nix run .#tocar -- --parar`, lo del panel).
- **Las capturas de pantalla llevan xmobar con IPs y nombres de máquinas**: recórtalas o
  difumínalas antes de publicar nada.
- **Comprobar que las máscaras suman lo que dura la canción** (si no, la sección se repite):
  `grep -oE 'seccion "<[^>]*>"' x.tidal | grep -oE '<[^>]*>' | while read -r m; do echo "$m" | tr -d '<>' | tr ' ' '\n' | awk -F'!' '{s+=($2==""?1:$2)} END{print s}'; done | sort | uniq -c`
- **¡`pw-record --target "<sink>.monitor"` puede grabar el MICRO!** En el Mac con Asahi, ese
  nombre no casa con ningún nodo y pw-record se engancha a la vez al monitor (solo el canal
  izquierdo) y al micro de la casa: la grabación sale mono y con la habitación dentro. Pasó y
  se publicó (20-dic). Tampoco vale `pw-record --target "$(pactl get-default-sink)" -P
  stream.capture.sink=true`: graba TODO lo que suene en el ordenador. Graba siempre con `nix run .#rec`
  y mira antes de publicar que los dos canales tienen música (L y R por separado con
  `volumedetect`; R a -91 dB = algo va mal).
- **Grabar del monitor de los altavoces de un Mac con Asahi** (`audio_effect.j316-convolver.monitor`)
  mete su ecualización y su limitador: las dinámicas salen aplanadas (la explosión suena igual
  de fuerte que la intro). Graba la salida del estudio, no la de los altavoces.
- **El registro del Tidal del panel no enseña lo que recibe** (ghci con búfer): para saber si
  suena, mide el monitor (`pw-record` 4 s + `volumedetect`), no mires el registro.
- **Una ruta sin seguimiento bloquea el `git pull`** si alguien la ha subido mientras: muévela
  aparte y vuelve a tirar.
- **«(==): not supported for patterns» al combinar trozos por nombre** (`sin ["bombo"] punk`): con
  OverloadedStrings, `"bombo"` se toma por un patrón y compararlo revienta al tocar, no al compilar. Ponle
  firma a la función: `sin :: [String] -> [(String, ControlPattern)] -> [(String, ControlPattern)]`.
- **`n` sobre algo que ya es un patrón de control** (`n (escala …)`, si `escala` ya devuelve `n …`) es un
  error de tipos: Tidal rechaza esa capa y las demás siguen sonando, así que no se nota de oído. Pasa
  `.#check` a todo lo que se guarde.

## Trucos que funcionan

- **Automatización como función del tiempo** (Haskell puro): `sig (\t -> …)` con tramos
  (`| c < 64 = …`, con `c = fromRational t`). El filtro de «Opus de neón» se abre, se cierra en el
  corte, se abre de golpe en la subida y se apaga al final, en una sola función. En Strudel,
  lo mismo con `signal(c => …)`.
- **Bombeo (sidechain a mano)**: `bombeo = (|* gain (fast 4 $ range 0.3 1 saw))`. Funciona si la
  capa se re-dispara a menudo (acordes en `struct "t*16"`), porque el volumen se aplica al
  inicio de cada nota.
- **Escala por compás**: `scale "<minor minor minor harmonicMinor>" (p + acordes)`: un acorde
  mayor (el V) dentro de una tonalidad menor, solo en el compás que toca. En Strudel,
  `.scale("<F4:minor F4:minor F4:minor F4:harmonic minor>")`.
- **Redoble que se acelera**: `s "sd*<4 4 8 8 16 16 32 32>"` con máscara de 8 compases que
  empiece en un múltiplo de 8 (el `<>` cuenta por ciclo).
- **Sintes de SuperDirt que existen** (no inventes): superpiano, superpwm, supersaw,
  supersquare, superhoover, superchip, superstatic, entre otros. Bancos de muestras: los lista
  el registro de SuperDirt al arrancar (218), p. ej. `909`, `808bd`, `808oh`, `808cy`,
  `realclaps`, `hh`, `sd`, `cp`.

## Componer bajo demanda

El método entero (fases, puertas y qué es una canción «cerrada») está en la skill
`.claude/skills/componer/SKILL.md`.

## Canciones

Ver la tabla del README y `GUIA.org` (el bucle de trabajo y la bitácora). La de referencia es `tidal/roig-arena.tidal`: el resumen del viaje
de Pascual al concierto. Lápiz dibujando un corazón, nervios, lluvia y piano, vida extra, el
susto de la furgoneta y el arranque final.

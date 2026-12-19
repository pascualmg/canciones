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
  Lo instala el módulo `programs/music-production.nix` de los dotfiles (solo en el ordenador de música):
  - `superdirt-start` escucha en el puerto 57120; PID en `/tmp/superdirt.pid`, log en
    `/tmp/superdirt.log`.
  - `superdirt-rec fichero.wav` graba el monitor de la salida con pw-record.
  - Lleva sc3-plugins (MdaPiano, etc.) y carga las synths de SuperDirt (superpiano, supersaw,
    superchip, superfork, superstatic, superfm…). Si el log dice «instrument not found», faltan.
- **Emacs (Doom) + tidal.el**: aquí se toca y aquí lo ve Pascual.
  - `herramientas/tidal-cecilio.el` añade `tocar-cancion` (`SPC m p`), que guarda el fichero
    y lo manda entero, y `parar-cancion` (`SPC m s`).
  - Sin tocar el teclado de Pascual: `emacsclient --eval '(tidal-send-string "...")'`.
  - Para que lo vea: el frame se llama `scratchpad-emacs` (Mod+e).
- **Samples propios**: `samples/<nombre>/*.wav` en el repo, copiados a `~/samples/<nombre>/`
  en el ordenador de música. Al añadir uno hay que **reiniciar SuperDirt**. Solo licencias libres (CC0
  ideal); el origen se apunta en el README.

## Cómo se trabaja (lo que funciona)

1. **Una capa por línea** (`d1`…`d16`), cada una con su comentario de intención.
2. **Estructura con máscaras**: `seccion "<f!16 t!56>"` (definida en la cabecera) enciende
   la capa del compás 16 al 71. Así una canción entera es un solo fichero que se toca de
   principio a fin con `resetCycles`.
3. **Armonía por grados**: `escala o p = n (toScale menor (p + grados) + o)`; los acordes
   salen de `grados`, y todo lo melódico los sigue solo.
4. Para auditar un trozo: `setCycle 58` salta al compás 58.
5. **Commit tras cada cambio que a Pascual le guste.** Autor `Cecilio <info@pascualmg.dev>`,
   sin líneas de coautoría.

## Grabar y masterizar

1. `tocar-cancion` (carga todo) y, a la vez, `superdirt-rec bruto.wav` + `resetCycles`.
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
- **Strudel**: no hagas aritmética sobre un control ya hecho (`n(...).add` falla). Mete la
  suma dentro de la cadena, antes de `n()`. `~!39` no vale en mini-notación: usa `.mask(...)`.
- **Strudel robando el foco**: inyectar con xdotool le quita el teclado a Pascual y lo que
  teclea acaba en el código («gr», «ola», «delay(.um3»…). Para trabajar en directo, Tidal
  por emacsclient.
- **el ordenador de música usa fish**: por ssh, siempre `ssh el ordenador de música bash -s <<'EOF'`.
- **ffmpeg por ssh se come el stdin del script**: usa `-nostdin`.
- **La lluvia de Matrix (glmatrix) se come 3 núcleos**: si el ordenador de música va lento o la grabación de
  pantalla petardea, es eso.
- **No reinicies pipewire** sin preguntar: puede dejar a Pascual sin audio en una llamada.
- **Las capturas de pantalla llevan xmobar con IPs y nombres de máquinas**: recórtalas o
  difumínalas antes de publicar nada.

## Canciones

Ver la tabla del README. La de referencia es `tidal/roig-arena.tidal`: el resumen del viaje
de Pascual al concierto. Lápiz dibujando un corazón, nervios, lluvia y piano, vida extra, el
susto de la furgoneta y el arranque final.

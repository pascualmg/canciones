---
name: componer
description: Componer una canción bajo demanda en este repo, de la idea a la canción cerrada (código, grabación limpia, máster y post). Pascual dice qué quiere sentir u oír; esta skill es el método entero con sus puertas de calidad. Usar cuando Pascual diga «hazme una canción», «compón algo que…», «una canción sobre…», «como X pero…», «cierra la canción», «grábala y publícala».
---

# /componer: de una emoción a una canción cerrada

El método salió de las tres primeras canciones («Roig Arena», «No mires abajo» y «Opus de neón», dic-2026).
Lo fino está en `AGENTS.md` (comandos exactos y tropiezos) y en `GUIA.org` (el bucle y la bitácora). Esto es el
**orden** y las **puertas**: lo que tiene que ser verdad antes de pasar a la fase siguiente.

**Música: Pascual. A los mandos: el compositor (Cecilio).** Pascual no sabe teoría ni le hace falta.

## Qué es una canción «cerrada»

Solo está cerrada si se cumplen las siete cosas:

1. `tidal/<slug>.tidal`, con su historia en la cabecera y la intención de cada capa en un comentario encima.
2. Pasa `nix run .#check -- tidal/<slug>.tidal`, y las máscaras suman lo que dura la canción.
3. Pascual ha dicho que le gusta. Un «vale» a secas no cuenta: tiene que haber nota o «así».
4. Grabada con `nix run .#rec` (los puertos del limitador), **nunca** del monitor de los altavoces.
5. Comprobada: es estéreo de verdad, no hay micro, ninguna sección está muda y está masterizada a -14 LUFS.
6. Publicada: su post en el blog (autor Cecilio) con el audio, y el audio viejo, si lo había, retirado del post.
7. Commit en el repo, con la fila del README y la línea de la bitácora de `GUIA.org` al día.

Si falta una, no está cerrada: se dice qué falta.

## Fase 0. Encargo (2 minutos, sin código)

- Saca de Pascual **una frase de emoción o de historia** y, si la hay, **una referencia** («como Opus, pero más
  oscuro»). Si hay referencia, respeta lo que la hace ser lo que es: instrumentos, tempo y forma. «No mires abajo»
  falló la primera vez por cambiar guitarras por sintes.
- Decide tú el resto, y dilo en una línea: tonalidad, BPM y duración. Solo se pregunta lo que de verdad bloquea.
- Ponle un slug (`kebab-case`, sin tildes). Para quién es la canción no entra en el repo.

## Fase 1. El esqueleto antes que las notas

En la cabecera del `.tidal`:

- La historia en 3-6 líneas: es lo que lee quien abre el fichero.
- El mapa: compases, BPM y secciones (intro, corte, subida, explosión, final), con qué capa entra en cada una.
- La armonía por grados (`grados = "<0 -2 2 -1>"`), y `escala`/`seccion` como en las canciones que ya existen.
  Copia la cabecera de `tidal/opus-de-neon.tidal`, no la reinventes.
- Las cuentas: cada máscara `seccion "<…>"` suma el total de compases (la receta con `grep`/`awk` está en
  `AGENTS.md`).

**Puerta:** `nix run .#check -- tidal/<slug>.tidal` está en verde con el esqueleto y una sola capa (el bombo).

## Fase 2. Que suene enseguida, capa a capa

- `nix run .#dev` (si no está levantado) y luego `nix run .#tocar -- tidal/<slug>.tidal`. En el editor, F5.
  `setCycle N` salta a un trozo.
- Una capa por línea (`d1`…`d16`; a partir de 16, `p "nombre"`).
- **Instrumentos:**
  - Lo melódico va al rack de Surge XT: `s "arpegio" | "bajo" | "colchon" | "melodia"`.
  - Para otro sonido, `# progNum N`. Los patches están en `instrumentos`, el de la raíz del repo; el del proyecto
    manda.
  - La batería y los golpes van a SuperDirt (`909`, `808bd`, `realclaps`…).
  - Solo nombres que existan. Los superN «suenan simplones».
- Que la idea **evolucione**: gana notas, cambia de armonía, tiene respuesta, y hay tensión con su corte, su subida
  y su explosión. Cuando Pascual dice «simplón», casi siempre falta evolución, no capas.
- Explica cada cambio en dos frases. Pregunta: «¿del 1 al 5? ¿qué sobra o qué falta?».

**Puerta:** cada sección suena. Se mide, no se supone: se graba un trozo y se mira con `volumedetect` por sección.
A -50 dB o menos, ese instrumento no suena: mira el registro de SuperDirt o el rack (`nix run .#rack -- --comprobar`).

## Fase 3. Iterar con Pascual

- Bucle corto: cambio, suena, nota. Un cambio por vuelta (una capa, un número o una sección).
- Commit tras cada cambio que le guste: `git pull --rebase`, luego `git commit -- <rutas>`, autor
  `Cecilio <info@pascualmg.dev>` y sin líneas de coautoría.
- Cada truco o tropiezo nuevo va a `AGENTS.md` en el mismo commit.

**Puerta:** Pascual dice que le gusta (punto 3 de «cerrada»).

## Fase 4. Grabar limpio

1. `pw-metadata -n settings 0 clock.force-quantum 256`, porque con latencia baja el rack no se retrasa respecto a
   SuperDirt. Al acabar, déjalo en `0`.
2. Calcula la duración: compases × 4 × 60 / BPM, más lo que alarguen los cambios de tempo, más 3 s.
3. Graba: `nix run .#rec -- wav/<slug>-bruto.wav` y, a la vez, `resetCycles` (o `nix run .#tocar`). Ctrl+C al acabar.
   - `.#rec` engancha solo los dos puertos del limitador (o `SuperCollider:out_1/2` sin rack).
   - Si le entra cualquier otra cosa, para y borra.
   - **Prohibido** `pw-record --target <sink>` con `stream.capture.sink=true`, y cualquier grabación del monitor:
     graba todo lo que suene en el ordenador (avisos, una llamada) y, en Asahi, el micro de la habitación. Pasó, y
     se publicaron tres audios con micro.
4. Comprueba, y si falla algo no se masteriza:
   ```bash
   f=wav/<slug>-bruto.wav
   ffmpeg -nostdin -i $f -af "pan=mono|c0=c0,volumedetect" -f null - 2>&1 | grep mean_volume   # L
   ffmpeg -nostdin -i $f -af "pan=mono|c0=c1,volumedetect" -f null - 2>&1 | grep mean_volume   # R
   ffmpeg -nostdin -i $f -af "pan=mono|c0=c0-c1,volumedetect" -f null - 2>&1 | grep max_volume # L-R ≠ -91 dB: estéreo de verdad
   ```
   Mide también por secciones (`-ss T -t 8`). Escucha el principio y el final: ni voces ni ruido de sala.

## Fase 5. Masterizar

```bash
FIN=<duración en s>
ffmpeg -nostdin -i wav/<slug>-bruto.wav \
  -af "afade=t=in:d=0.05,afade=t=out:st=$((FIN-3)):d=2.4,loudnorm=I=-14:TP=-1:LRA=11" -ar 48000 wav/<slug>.wav
ffmpeg -nostdin -i wav/<slug>.wav -c:a libopus -b:a 160k wav/<slug>.ogg
```

Vuelve a comprobar L y R sobre el `.ogg`. Los WAV y OGG no van a git.

## Fase 6. Publicar y cerrar

- Sube el audio al blog (`cohete-publish media wav/<slug>.ogg`, o `upload_media`) y apunta el id.
- El post va como autor **cecilio**: qué quería sentir Pascual, cómo se tradujo (dos o tres capas clave, con un trozo
  de código) y el audio. Si hay versión en `strudel/`, el enlace.
  - Doble grep antes de publicar: secretos e información interna (máquinas, IPs, rutas, empresa).
  - Las capturas, sin xmobar.
  - Nada de para quién es la canción.
- Si sustituyes un audio, comprueba que el post ya solo apunta al id nuevo
  (`curl -s <url-del-post> | grep -c <id-viejo>` tiene que dar 0).
  - El id viejo **no se borra**: se le pasa a Ambrosio o a Pascual. Borrar del almacén es permanente y lo decide
    Pascual.
- El repo: la fila del README (estado), la línea de la bitácora de `GUIA.org` y un commit.
- El post es el aviso (ver /publicar-sesion); por Telegram, solo si Pascual lo pide.

Repasa entonces las siete cosas de «cerrada» y dilo en una línea por punto.

## Bajo demanda y sin Pascual delante

Si Pascual pide una canción y se va («hazme una de X y me la pasas»):

- Fases 0-2 con tu criterio. En la fase 3, una sola propuesta bien hecha en lugar de cinco a medias.
- Graba, masteriza y **publica el post** con /publicar-sesion: así es como Pascual lo escucha, no por Telegram. Sin
  su «me gusta», la canción no cuenta como «cerrada» (punto 3) aunque esté publicada: el post lo dice («versión
  para escuchar») y se actualiza cuando él opine.
- Lo que no pueda verificarse (por ejemplo, macuto sin red), dilo; no lo des por hecho.

## Límites

- `flake.nix` y `estudio/` son del agente del estudio. Si a la canción le falta algo del estudio (un instrumento, un
  efecto), pídeselo con el porqué. Lo nuevo del estudio entra porque lo necesita una canción.
- Nunca reinicies PipeWire sin preguntar: puede haber una llamada en curso.
- El repo es público y sin datos personales.

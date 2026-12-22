# AGENTS.md: el conector de λAMBDA

`herramientas/lambda/lambda` es el conector de λAMBDA: los **verbos del dominio** para hacer una jam en directo con el
estudio, cada uno con sus **guardas**. Un agente (o una persona) que lo use no necesita saber de ficheros, scripts ni
procesos: habla en el idioma de la jam. Lo cuida Cecilio: cada tropiezo nuevo de una sesión se convierte aquí en una
guarda o en una regla, el mismo día.

Las reglas de música de fondo están en el `AGENTS.md` de la raíz («Jams en directo»). Este fichero es el del conector.

## Los verbos

| Verbo | Qué hace | Guardas |
|---|---|---|
| `tocar [F] -s "…"` | manda un cambio (fichero o stdin) con su subtítulo arriba | sin subtítulo no toca; subtítulo ≤ 3 líneas de 80; `.#check` antes de mandar; avisos de música (abajo); aviso con más de 10 capas |
| `callar CAPA…` | silencia capas (`calla`) | `.#check` |
| `solo CAPA…` | suenan solo esas (`soloEstas`) | `.#check` |
| `todo-suena` | quita mutes y solos | |
| `tempo BPM` | `setcps` | en directo, nada por debajo de 125 |
| `subida` | redoble que acelera y se va el bombo | la explosión es un `tocar` y luego `todo-suena` |
| `estado` | compás, BPM, frecuencia del motor, capas que suenan, grabación y directo | |
| `grabar F` / `parar-grabar` | `.#rec`, apuntando su PID | se para por PID, nunca por patrón |
| `emitir` / `cerrar` | `.#directo --emitir` en el escritorio 7 / cierra OBS | espera a «Streaming Start»; cierra por PID (TERM y, si no, KILL) |
| `fin` | `hush`, para la grabación y cierra el directo | |

Estado del conector: `.data/lambda/` (momentos, PIDs, si se está en directo).

## Avisos de música (guardas que no bloquean)

Salen de las dos primeras sesiones (21-dic-2026). Cada uno tiene detrás un veredicto de Pascual:

- Más de 140 BPM y semicorcheas seguidas en algo grave o distorsionado → «bugggg» (zumbido).
- Supersaw ensanchado con `jux` de milisegundos → chirría en cascos abiertos.
- Ácido (`supersquare` con resonancia) con el filtro por encima de ~900 Hz → estridente.
- Voz acelerada al doble → «ardilla rota»: la voz, hacia abajo.
- Más de ~10 capas → no se oye ninguna y no se sabe qué molesta.

Bloquean (no se manda nada): un cambio que no evalúa, un subtítulo de más de 3 líneas o que no existe, y en directo
un tempo por debajo de 125 BPM («lentorro»).

## Cómo se cuida

1. Tras cada sesión, cada veredicto nuevo («esto chirría», «esto cansa») se convierte en una guarda o en un aviso, con
   su porqué en esta tabla.
2. Los procesos se paran **solo por PID**: `pkill -f` y `pgrep -f` se encuentran a sí mismos y matan la consola de
   quien los lanza.
3. Lo que el conector no sepa hacer todavía se hace a mano y, si se repite, se convierte en verbo.

## Pendiente

- Servirlo también como conector MCP (mismos verbos como herramientas), para que cualquier IA lo use sin terminal.
- `explosion` con el estado de antes de la subida guardado, para no tener que reescribir las capas.
- Rotar la grabación sola antes del límite de 4 GB del WAV.

## Verlo sonar en Emacs (`lambda-vivo.el`)

Lo que hace Strudel en el navegador, en el Doom: `M-x lambda-vivo` en el buffer de una canción ilumina las capas que
suenan en el compás actual (según sus `mask "<t!8 f!16 …>"`), apaga las calladas y pone arriba compás, sección (de la
línea `-- Intro 16 · A 16 · …` de la cabecera) y barra de progreso. Lee `.data/compas` cada medio segundo.

- Cargarlo desde fuera (emacsclient) **siempre dentro de `run-at-time`** y con `debug-on-error` a nil: un error en
  `server-execute` abre el depurador y el Emacs deja de contestar a emacsclient (se sale con `q` en `*Backtrace*`).
- En Elisp, `split-string` y compañía **pisan los datos de la última búsqueda**: guarda `match-end` antes de llamar a
  nada (por no hacerlo, el primer intento se quedó en un bucle infinito).
- Pruébalo antes en un Emacs aparte: `emacs -Q --batch -l lambda-vivo.el --eval … </dev/null` (sin `</dev/null`, el
  modo batch espera la entrada y parece colgado).

### Nota a nota, como Strudel

1. `lambda tocar` no manda el cambio tal cual: `marca-posiciones.pl` envuelve cada cadena de mini-notación en
   `(deltaContext COL LINEA "…")`, así Tidal sabe en qué línea y columna del fichero está cada nota. No toca
   comentarios, el nombre de `p "capa"` ni las cadenas de listas (`calla ["bajo"]`). Lo marcado va a
   `.data/lambda/envio.tidal`; el `.#check` se pasa sobre el original.
2. `lambda vivo` (una vez por arranque del panel) mete en el Tidal del panel el hilo de `vivo.ghci`: cada 40 ms pregunta
   qué eventos suenan en este instante (respetando mute y solo) y escribe sus posiciones en `.data/lambda/sonando`.
3. `lambda-vivo.el` lee ese fichero cada 50 ms e ilumina esas notas, con un color por capa (d1 naranja, d2 cian, d3 lima…) y una estela subrayada de 0,25 s (`lambda-vivo-estela`) al acabar, en `.data/jam-cambio.tidal` (el fichero
   que se mandó). Las posiciones son del fichero enviado: hay que mirar ese, no la canción original.

Medido en Tidal 1.10: en `"a [b c]"` la `a` es la columna 1 y la línea 1, y `deltaContext x y` les suma `x` e `y`.

## Tropiezo (22-dic): el editor de «nix run .#directo» no carga herramientas/
En el directo, el Emacs de la pantalla :1 abrió jam-cambio.tidal sin lambda-vivo (no se encendía nada) y sin servidor
para emacsclient. Arreglo en caliente: en su ventana, con xdotool, `M-:` y
`(progn (load ".../herramientas/lambda.el") (lambda-vivo ".../canciones/"))`. Pendiente del agente del estudio
(estudio/ es suyo): que el editor del directo cargue herramientas/*.el como el de .#ide, y que arranque con el punto
arriba (se abría al final del fichero, donde no se ven las capas). Además, el ffmpeg de aurin no trae x11grab: para
grabar la pantalla del directo, el de nixpkgs#ffmpeg-full.

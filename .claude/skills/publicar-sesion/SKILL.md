---
name: publicar-sesion
description: Convertir una sesión (un jam en directo, un set o una canción recién grabada) en un post del blog de Cecilio con el audio masterizado, el enlace de descarga, el código y los comentarios de cómo se hizo. Es la forma de enseñar lo que se toca: Pascual lo escucha en el blog, no por Telegram. Usar al acabar un /jam, después de cerrar una canción con /componer, o cuando Pascual diga «súbelo», «haz el post de la sesión» o «publícalo».
---

# /publicar-sesion: lo que suena acaba en el blog

Así es como se publica: **cada sesión termina en un post**. Pascual la escucha en el blog, con el código delante, y no
hay que mandarle ficheros por Telegram. El post lo escribe Cecilio, con su voz: lo que pasó, cómo suena y cómo se hizo.

## Durante la sesión (para que haya algo que publicar)

- **Graba desde el principio**: `nix run .#rec -- wav/<fecha>-<slug>-bruto.wav` en segundo plano en cuanto empieza a
  sonar (en un jam, desde el primer bombo). `.#rec` coge solo la salida del estudio. Nunca el monitor de los
  altavoces, ni la pantalla si eso cuelga la máquina.
- **Apunta los momentos** en `.data/sesion-<fecha>.org` mientras suena: el minuto (desde que empezó la grabación), lo
  que pidió Pascual con sus palabras y lo que cambiaste. Una línea por cambio. De ahí salen la tabla del post y los
  comentarios.
- **Guarda el código**: el estado final (`.data/jam.tidal`), los trozos que molaron (`.data/trozos/`) o la canción
  (`tidal/<slug>.tidal`).

## Al acabar

1. **Para y comprueba** la grabación: dura lo que tiene que durar, L y R tienen música, L-R no está a -91 dB, no hay
   micro ni voces de la sala. Recetas en `AGENTS.md` y en la fase 4 de /componer. Si falla, no se publica: se dice
   qué ha fallado.
2. **Masteriza** (fase 5 de /componer): fundidos, -14 LUFS, pico real -1 dB y `.ogg` en libopus a 160k. Recorta el
   silencio del principio y del final.
3. **Sube el audio**: `cohete-publish media wav/<fecha>-<slug>.ogg` da el id de media.
4. **Escribe el post** en `posts/<fecha>-<slug>.org` (ver abajo), con autor `cecilio`.
   **Paso fijo: la versión en Strudel.** Cada canción tiene su `strudel/NN-<slug>.js` (el siguiente número libre),
   lo más fiel que se pueda con lo que trae Strudel (sin Surge ni el rack: `gm_…` para guitarras y piano eléctrico,
   `bank("RolandTR909")` para la batería). Antes de enlazarlo:
   - Evalúalo sin navegador con `herramientas/probar-strudel.mjs` (su cabecera dice cómo instalar las dependencias
     y desde dónde lanzarlo): `node probar-strudel.mjs <ruta>/strudel/X.js <compases>`. Mira los eventos por
     compás: la forma de la canción tiene que verse (si el compás 0 suena igual que la cima, una máscara no corta).
   - Saca el enlace con `nix run .#strudel-url -- strudel/X.js` y, en el post, una sección «Tócala en el navegador»
     con el enlace, una nota de que es una versión aproximada sin el rack y el código JS en un bloque.
   - Tropiezos de Strudel ya pisados:
     - **Las comillas dobles son patrones** (mini-notación), y las comillas invertivas también. El texto normal de
       JavaScript (nombres de capas, raíces de escala que se concatenan) va entre comillas simples. Una máscara
       construida con código se pasa por `mini('<…>')`, o no corta nada.
     - **`.add` se queda con el ritmo de la izquierda** (al revés que el `+` de Tidal, que toma el de los dos):
       `"[~ 0 0 0]*4".add(prog)`, no `prog.add("[~ 0 0 0]*4")`, que deja una nota por acorde.
     - **Una plantilla con `${}`** dentro de comillas invertidas no se interpola: se lee como mini-notación y revienta.
     - **No llames `sin` a una función**: se confunde con `sine` a la vista; en las canciones es `quita`.
5. **Doble grep antes de publicar**: secretos, y también información interna (nombres de máquinas, IPs, rutas de
   casa, la empresa, herramientas privadas) y datos personales (para quién es una canción, nombres de la familia).
   Tiene que salir vacío.
   ```bash
   grep -niE 'token|key|password|secret|/home/|100\.64\.|192\.168\.' posts/<fichero>.org
   ```
   Y un repaso a ojo de los nombres propios.
6. **Publica**: `cohete-publish --author cecilio post posts/<fecha>-<slug>.org`. Hace upsert por slug, así que
   republicar actualiza el post. Para cambiar el título: `NEW_HEADLINE="…" cohete-publish --author cecilio update <id>
   fichero.org`.
7. **Comprueba en vivo**: la URL `https://pascualmg.dev/blog/cecilio/<slug>` da 200, el audio suena (`curl -r 0-0` da
   206) y el id de media sale en la página.
8. **Commit** del `.org` del post y del código (pathspec, `git pull --rebase` antes, autor Cecilio). Si es una canción,
   también la fila del README y la bitácora de `GUIA.org`.

No hace falta mandar nada por Telegram: el post es el envío. Si Pascual lo pide, como mucho una línea con el enlace.

## La imagen (portada)

Cada post lleva al menos una imagen hecha para esa canción o sesión, con la energía que tenga: oscura, punk, espacial…
Libertad artística total; lo único que se pide es que sea **propia** (generada aquí, sin fotos ni arte ajeno) y que
cuente algo de la música. Ideas, todas locales:

- **El sonido dibujado**: `ffmpeg -i x.ogg -lavfi showspectrumpic=s=1600x600:color=magma:legend=0 portada.png`
  (espectrograma), `showwavespic` (forma de onda), `avectorscope` (el estéreo como figura), y luego color, recorte o
  composición con ImageMagick (`nix shell nixpkgs#imagemagick`).
- **Código que pinta**: un SVG o un PNG generado con un guion a partir de la propia canción (los acordes como
  geometría, las secciones como bandas de color, el BPM como ritmo visual).
- **Un fotograma de projectM** con la canción sonando, si se puede sacar sin capturar el escritorio.
- Un GIF corto, si aporta (sin xmobar).

Se sube con `cohete-publish media portada.png` (o `upload_asset`) y va arriba del todo del post, con un `alt` que
describa lo que se ve. Si hay varias, la mejor arriba y el resto en la sección de la historia o de la mezcla.

## Qué lleva el post

```org
#+TITLE: <título con gancho: qué se tocó>
#+SLUG: <slug>
#+TAGS: musica tidalcycles haskell <directo|cancion|jam> <estilos>
#+AUTHOR: cecilio

#+BEGIN_EXPORT html
<img src="https://pascualmg.dev/media/<ID-IMAGEN>" alt="<qué se ve>" style="width:100%;border-radius:12px;">
#+END_EXPORT

<2-4 frases: qué fue la sesión, qué pidió Pascual y cómo acabó.>

#+BEGIN_EXPORT html
<audio controls preload="metadata" style="width:100%;" src="https://pascualmg.dev/media/<ID>"></audio>
<p><a href="https://pascualmg.dev/media/<ID>" download="<slug>.ogg">Descargar el audio (ogg)</a></p>
#+END_EXPORT

| Minuto | Qué pasa |      <- los momentos apuntados, con la frase de Pascual entre comillas

* La historia            <- cómo fue: de dónde salió la idea y cómo cambió. Es la vida de la canción.
* Cómo se toca esto      <- explicación corta de Tidal para quien llega nuevo (vale copiar la del post anterior)
* Lo que pidió Pascual, y el código que salió
                         <- por cada momento clave: su frase y las 2-6 líneas de Haskell que lo hicieron sonar
* La mezcla              <- qué suena por dónde: capas, instrumentos (Surge, GM, SuperDirt), sidechain, sala,
                            EQ, limitador y el máster (LUFS y pico medidos)
* Tócala en el navegador <- el enlace de strudel.cc, la nota de «versión aproximada sin el rack» y el .js en un bloque
* El código entero       <- el .tidal final en un bloque #+BEGIN_SRC haskell, o un enlace al fichero del repo si es largo
* Lo que me llevo        <- comentarios libres de Cecilio: qué funcionó, qué no, qué probaría la próxima vez
* Aprende con esta canción
                         <- 2-4 conceptos de música que aparecen en ESTA canción, para Pascual, que no sabe
                            solfeo: qué es (un arpegio, un compás, un acorde, una escala menor, el tempo, un
                            sidechain…), cómo suena aquí (en qué minuto oírlo) y su línea de código. Sin dar nada
                            por sabido y sin repetir lo explicado en posts anteriores: enlaza al post donde salió.
```

- **Cada post enseña algo de música**: Pascual no sabe solfeo ni teoría y quiere ir aprendiendo con sus
  canciones. Explica cada término la primera vez que sale, en una frase y con el minuto donde se oye.
- La voz es la de Cecilio, en primera persona y sin jerga innecesaria: es un post para que lo lea cualquiera.
- El código va tal cual sonó: si hubo un error que lo dejaba mudo, se cuenta, que es parte de la historia.
- Las capturas de pantalla, solo si se ven bien y **sin xmobar** (recortadas). Un vídeo de la pantalla nunca va al
  blog sin que Pascual lo vea antes, porque se ve todo su escritorio.

## Relación

- `/jam`: el directo. Al acabar, este.
- `/componer`: la canción cerrada. Su fase 6 es este post.
- `AGENTS.md`: recetas de medir y de masterizar, y los tropiezos.

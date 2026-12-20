---
name: jam
description: Improvisar música en directo con Pascual, casi en tiempo real. Algo suena en segundos y se va cambiando según lo que él pida («más oscuro», «quita el bombo», «que suba»), capa a capa y sin parar la música. Usar cuando diga «jam», «pon algo y vamos cambiando», «improvisa», «suena algo ya», «modo directo», «tócame algo rollo X». Si lo que sale le gusta, se pasa a /componer para cerrarla como canción.
---

# /jam: la música no se para

Lo contrario de /componer. Aquí no hay esqueleto, cuentas, grabación ni post: hay **algo sonando en menos de un
minuto** y un bucle corto de «pides, cambio, suena». La canción se va formando sola. Si le gusta, se guarda y se
cierra con /componer.

## Reglas del directo

1. **Primero sonido, luego charla.** Al primer «jam», que suene algo en menos de 60 s: un bombo, un bajo y un
   acorde. Ya habrá tiempo de afinar.
2. **Un cambio por petición**, y se manda solo lo que cambia: una o dos sentencias, nunca la canción entera ni un
   `hush`. La música no se corta entre cambios.
3. **Respuesta corta**: una línea con lo que has cambiado («bajo una octava abajo y con filtro»), y nada más. Pascual
   escucha, no lee.
4. **Traduce sensaciones a música**, sin pedir teoría:
   - «Más oscuro»: modo menor o frigio, notas más graves y filtro cerrado (`lpf`).
   - «Más alegre»: modo mayor y una octava arriba.
   - «Más caña»: más capas, `distort`, la caja a semicorcheas, o subir los cps un poco.
   - «Más calma»: quitar la batería, `room` y `size` grandes, `slow 2`.
   - «Que suba»: un `seccion` que vaya metiendo capas, o un filtro que se abra con `slow 8 $ range 300 5000 sine`.
   - «Que pare de golpe»: silencia la capa un compás con `mask "<f t>"`.
5. **Si da error, arréglalo en silencio** y vuelve a mandarlo. El bucle que ya sonaba sigue sonando mientras tanto.
6. **Se graba desde el primer bombo** (`nix run .#rec` en segundo plano) y se apuntan los momentos; al acabar, la
   sesión se publica con /publicar-sesion. Durante el jam no se para la música para nada de eso.

## La latencia (lo que se mide en el jam)

De «pides» a «suena» hay tres tramos. Medido el 20-dic, con el estudio en macuto y el agente en aurin:

- Mandar el cambio (ssh + `nix run .#tocar`, con la conexión ssh ya abierta): unos 0,1 s.
- Tidal y el rack: el cambio entra en el siguiente golpe del patrón; SuperDirt añade unos 0,2-0,3 s de colchón.
- **Pensar y escribir el cambio: casi todo el tiempo**, y así tiene que ser. Pascual: «el tiempo que necesites tú no
  es negociable, para hacerlo bien de verdad». Se recorta la fontanería (una sola orden por cambio: escribir, añadir a
  `jam.tidal` y `tocar`), nunca el pensar ni la comprobación de que suena bien.
- Lo que obliga a reiniciar algo (sonidos nuevos en `instrumentos`) corta la música unos 20 s: avisa antes, y
  mejor ten los sonidos ya cargados antes de empezar.

## Cómo se manda

El estudio tiene que estar levantado (`nix run .#dev`; sin terminal, `nix run .#dev -- -t=false`). Tidal lee
`.data/tidal.in`.

- **El estado entero** vive en `.data/jam.tidal`: es lo que suena ahora. Al cambiar algo, cambia también la línea en
  ese fichero, para que no se pierda nada.
- **El cambio** se escribe en `.data/jam-cambio.tidal` (solo las sentencias nuevas o tocadas) y se manda con
  `nix run .#tocar -- .data/jam-cambio.tidal`. Esto trocea las sentencias y las añade a `tidal.in`.
- Para ganar un segundo cuando el estudio está en otra máquina, una sola orden por ssh que escriba el cambio y llame a
  `tocar`. No abras otra sesión por cada cambio.
- **Los errores** de ghci salen en el registro del panel: la pestaña tidal de process-compose o
  `.data/process-compose.log`. Míralo tras cada envío.

Arranque típico (en `.data/jam.tidal`):

```haskell
setcps (120/60/4)
let escala o p = n (toScale [0,2,3,5,7,8,10] p + o)
p "bombo"   $ s "bd*4" # orbit 1 # gain 1.1
p "bajo"    $ escala (-24) "<0 0 -2 -3>" # s "bajo" # legato 0.8
p "colchon" $ escala 0 "<[0,2,4] [-2,0,2]>" # s "colchon" # legato 1
```

- Capas melódicas: `s "arpegio" | "bajo" | "colchon" | "melodia"`, las del rack de Surge XT. Otros sonidos, con
  `# midicmd "program" # progNum N`; la lista está en `instrumentos`.
- Batería: los samples de SuperDirt (`bd`, `sn`, `hh`, `909`, `808bd`, `realclaps`…).
- Nombres de capa con `p "nombre"`, nunca `d1`…`d16`. Así «quita el bajo» es `p "bajo" silence`, y nadie tiene que
  acordarse de qué número era.

## Cuando le gusta

- «Guárdala» o «esto mola»: copia `.data/jam.tidal` a `tidal/<slug>.tidal`, ponle la cabecera de historia (qué pidió
  y cómo fue cambiando) y sigue con /componer desde la fase 1 (esqueleto y secciones). El jam es el boceto; /componer
  la cierra.
- «Para»: `nix run .#tocar -- --parar`.

## Trozos: guardar lo que mola y mezclarlo en directo

Cuando un trozo le gusta («esta ha salido de la ostia»), se guarda entero en `.data/trozos/<nombre>.tidal`, y así se
puede volver a él, o saltar de uno a otro, sobre la marcha: `nix run .#tocar -- .data/trozos/<nombre>.tidal`.

Cada trozo es **autónomo**, para que suene igual venga de donde venga:

1. Primero silencia todas las capas conocidas: `mapM_ (\x -> p x silence) ["bombo","bajo",…]`. Así no se cuela
   nada del trozo anterior.
2. Lleva sus propios `setcps`, `let` (escala, acordes…) y `once` con los `progNum` de cada capa del rack.
3. Pasa `nix run .#check -- .data/trozos/<nombre>.tidal` antes de darlo por guardado. El 20-dic, una capa del espacio
   (`n (frigio …)`, que daba un error de tipos) no llegó a sonar, y nadie se dio cuenta hasta el check.

Si un trozo merece ser canción, se copia a `tidal/` y entra en /componer.

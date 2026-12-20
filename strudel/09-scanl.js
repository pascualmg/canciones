// SCANL: una canción que se pliega (versión Strudel, para tocarla en el navegador)
// Compuesta por Cecilio con carta libre, 20-dic-2026, con el ADN de la lista «Como Opus: melodías que crecen».
// La original está en tidal/scanl.tidal (Haskell), con los sintes de Surge XT. Esta es una versión aproximada con
// los sonidos de Strudel. 122 BPM, Fa menor, 128 compases.
//
// La forma es una función: las capas entran de una en una (como un scanl que va acumulando) y luego se van en
// OTRO orden. La última que queda es la primera que sonó: el motivo vuelve solo.
// (En Strudel, las comillas dobles son patrones; las simples, texto normal de JavaScript.)
// Aquí la forma se calcula con JavaScript: «suena(capa, seccion)» dice si una capa suena en una sección, y de ahí
// sale la máscara de cada capa.
setcpm(122 / 4)

const capas = ['motivo', 'colchon', 'bajo', 'pulso', 'fase', 'charles', 'melodia', 'textura']
const salida = ['pulso', 'charles', 'textura', 'melodia', 'bajo', 'colchon', 'fase']
const secciones = capas.length + 1 + salida.length          // 8 de subida, la cima y 7 de bajada = 16
const suena = (capa, sec) =>
  sec < capas.length ? capas.indexOf(capa) <= sec :          // subida: take (sec + 1) capas
  sec === capas.length ? true :                              // la cima: todas
  !salida.slice(0, sec - capas.length).includes(capa)        // bajada: quita las que ya se fueron
const forma = (capa) => mini(                                // 8 compases por sección; mini() lo vuelve patrón
  '<' + Array.from({ length: secciones }, (_, sec) => (suena(capa, sec) ? 1 : 0) + '!8').join(' ') + '>')

const prog = "<0 -2 2 -1>".slow(2)                           // Fa menor, Re bemol, La bemol, Mi bemol
const motivo = "<[0 2 4 7 4 2 0 2] [0 2 4 7 9 7 4 2]>"     // el ostinato: un arpegio que no cambia

$: n(motivo.add(prog)).scale("F5:minor").s("gm_epiano1").gain(.7)
  .pan(sine.slow(3).range(.3, .7)).room(.3).mask(forma('motivo'))._pianoroll()
$: n("[0,2,4]".add(prog)).scale("F4:minor").s("sawtooth").lpf(1100).attack(.4).release(1.5)
  .room(.5).gain(.2).mask(forma('colchon'))
$: n("0 ~ ~ 0 ~ ~ 0 ~".add(prog)).scale("F2:minor").s("sawtooth").lpf(600).decay(.3).sustain(.3)
  .gain(.55).mask(forma('bajo'))
$: s("bd*4").bank("RolandTR909").lpf(3000).gain(.9).mask(forma('pulso'))
$: s("~ ~ ~ ~ cp ~ ~ ~").bank("RolandTR909").room(.5).size(.8).gain(.55).mask(forma('pulso'))
// LA FASE: el mismo motivo en piano, una octava arriba, que se retrasa una semicorchea (1/16) en cada sección
$: n(motivo.add(prog)).scale("F6:minor").s("piano").late("<0 1 2 3 4 5 6 7>".slow(8).div(16))
  .lpf(4000).room(.5).size(.8).pan(.7).gain(.45).mask(forma('fase'))
$: s("~ hh ~ hh ~ hh ~ [hh hh]").bank("RolandTR909").pan(.6).gain(.5).mask(forma('charles'))
$: s("hh*16").bank("RolandTR909").degradeBy(.5).hpf(8000).pan(.35).gain(.3).mask(forma('charles'))
$: n("<[4 ~ ~ 2 ~ ~ 0 ~] [~ ~ 2 ~ 4 ~ 5 4] [4 ~ ~ 2 ~ ~ 0 ~] [~ ~ -1 ~ 0 ~ ~ ~]>").scale("F5:minor")
  .s("triangle").attack(.05).release(.6).delay(.3).delaytime(.375).delayfeedback(.35)
  .room(.45).size(.7).gain(.4).mask(forma('melodia'))
$: s("hh*16").bank("RolandTR909").hpf(9500).gain(perlin.slow(4).range(.08, .25)).pan(rand)
  .mask(forma('textura'))
$: s("~ ~ ~ ~ ~ ~ ~ white").decay(.08).sustain(0).hpf(3000).degradeBy(.5).room(.6).gain(.3)
  .mask(forma('textura'))

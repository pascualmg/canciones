// Roig Arena. Pascual compone, Cecilio a los mandos. 19-dic-2026
// Una sola cancion, 72 compases (unos 2 min 15 s) y vuelve a empezar:
//  0-7   LLEGADA: latido grave y el fondo oscuro
//  8-15  NERVIOS: el latido se acelera, tic tac, el bicho FM, ruido que sube
//  16-31 SOLO DE PIANO bajo la lluvia (gotas de piano y lluvia de ruido)
//  32-39 entra LA VIDA EXTRA sobre el piano; tartamudea antes de estallar
//  40-63 TODO JUNTO
//  64-71 FINAL: se va todo, piano, lluvia y una ultima vida extra
setcpm(128/4)
const grados = "<0 -2 -4 -3 0 2 -1 -3>"

// LATIDO (nervios): lub-dub grave que se acelera en los nervios
$: s("[bd bd] ~ ~ ~").bank("RolandTR909").lpf(180).gain(1.3)
  .fast("<1!8 2!8>").mask("<1!16 0!56>")

// TIC TAC de nervios y RUIDO que sube hacia el solo
$: s("rim*4").bank("RolandTR909").gain(.35).mask("<0!8 1!8 0!56>")
$: s("white*16").lpf(saw.range(300, 8000).slow(8)).decay(.08)
  .gain(saw.range(.05, .3).slow(8)).mask("<0!8 1!8 0!56>")

// LLUVIA: ruido fino a gotas, en el solo y en el final
$: s("white*16").hpf(5000).decay(.03).degradeBy(.5)
  .pan(rand).gain(.2).mask("<0!16 1!16 0!32 1!8>")

// PIANO, mano izquierda: arpegio que sigue los acordes (desde el solo hasta el final)
$: n("0 2 4 7 4 2".add(grados)).scale("A3:minor")
  .s("piano").velocity(.55).room(.7).gain(.8).mask("<0!16 1!56>")

// PIANO, gotas: notas agudas sueltas al azar, como lluvia en el cristal
$: n(irand(8).segment(8)).scale("A5:minor").degradeBy(.6)
  .s("piano").velocity(.4).room(.9).delay(.3).gain(.6)
  .mask("<0!16 1!16 0!32 1!8>")

// PIANO, melodia (el canto del solo)
$: note("<[e5 ~ c5 ~] [a4 ~ c5 ~] [f4 a4 d5 ~] [e5 ~ b4 ~] [e5 ~ c5 a4] [g4 ~ e5 ~] [d5 ~ b4 g4] [e5 ~ ~ ~]>")
  .s("piano").velocity(.75).room(.8).gain(.95).mask("<0!20 1!52>")

// LA VIDA EXTRA mutante, armonizada con los acordes
$: n("4 6 11 9 10 13 ~ ~".add(grados)
     .sometimesBy(.3, x => x.add(2))
     .off(3/16, x => x.add(4)))
  .scale("A4:minor").iter(4)
  .s("square").decay(.1).sustain(0)
  .lpf(perlin.range(900, 5000).slow(4))
  .delay(.35).delayfeedback(.45).room(.5).gain(.32)
  .mask("<0!32 1!32 0!8>")._pianoroll()

// VIDA EXTRA: tartamudeo antes del estallido y frase entera al caer (y al final)
$: note("[e6 g6]*2 [e6 g6]*2 [e6 g6]*4 [e6 g6 e7 c7 d7 g7]")
  .s("square").decay(.09).sustain(0).gain(.35).mask("<0!39 1 0!32>")
$: note("[e6 g6 e7 c7 d7 g7] ~ ~ ~")
  .s("square").decay(.09).sustain(0).delay(.3).delayfeedback(.4).gain(.35)
  .mask("<0!40 1 0!23 1 0!7>")

// REDOBLE del compas 36 al 39: sube hacia el estallido
$: s("sd*<4 8 16 32>").bank("RolandTR909").gain(.5).mask("<0!36 1!4 0!32>")

// BOMBO, SUB y PERCUSION: el cuerpo, en todo junto
$: s("bd*4").bank("RolandTR909").lpf(800).shape(.25).gain(1.2).mask("<0!40 1!24 0!8>")
$: n("~ 0 0 0".add(grados)).scale("A1:minor")
  .s("sawtooth").lpf(perlin.range(150, 500).slow(4)).lpq(8)
  .decay(.12).sustain(0).gain(.8).mask("<0!40 1!24 0!8>")
$: s("[~ lt]*2, ~ cp, hh*8").bank("RolandTR909")
  .degradeBy(.25).lpf(3000).room(.3).gain(.45).mask("<0!40 1!24 0!8>")

// EL BICHO FM: el sonido desconocido, en los nervios y en todo junto
$: n("<0 ~ 7 ~> ~ <3 5> ~".add(grados)).scale("A2:minor").degradeBy(.4)
  .s("sine").fm(perlin.range(2, 9).slow(3)).fmh(1.414)
  .decay(.6).sustain(0).vowel("<a o e u>")
  .pan(rand).room(.8).delay(.5).gain(.3).mask("<0!8 1!8 0!24 1!24 0!8>")

// FONDO oscuro, siempre
$: note("<[a2,e3,c4] [f2,c3,a3] [d2,a2,f3] [e2,b2,g#3] [a2,e3,c4] [c3,g3,e4] [g2,d3,b3] [e2,b2,g#3]>")
  .s("sawtooth").attack(.8).release(2)
  .lpf(perlin.range(300, 1800).slow(8)).lpq(perlin.range(2, 8).slow(5))
  .pan(sine.slow(7)).room(.9).gain(.15)

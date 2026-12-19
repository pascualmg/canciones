// «Primera», versión 2: ahora tiene viaje. Cecilio y Pascual, 19-dic-2026.
// 64 compases (~2 min) y vuelve a empezar:
//  0-7 INTRO · 8-15 entra el BAJO · 16-23 el ARPEGIO · 24-31 el PIANO
//  32-39 BREAK: se va el bombo, redoble que acelera, ruido que sube
//  40-55 DROP: todo a la vez · 56-63 LOCURA: ácido, arpegio x2, saturación
setcpm(124/4)

// BOMBO: fuera solo en el break.
$: s("bd*4").bank("RolandTR909").gain(1.1)
  .mask("<1!32 0!8 1!24>")

// CHARLES y PALMADA: desde el compás 4, fuera en el break.
$: s("~ hh ~ oh").bank("RolandTR909").gain(.55)
  .mask("<0!4 1!28 0!8 1!24>")
$: s("~ cp").bank("RolandTR909").room(.3).gain(.6)
  .mask("<0!8 1!24 0!8 1!24>")

// BAJO galopante: entra en el 8.
$: note("<a1 f1 d1 e1>").struct("~ x x x")
  .s("sawtooth").lpf(slider(700, 200, 2500)).lpq(6)
  .decay(.15).sustain(0).gain(.8)
  .mask("<0!8 1!24 0!8 1!24>")

// ARPEGIO: entra en el 16; en la locura va al doble de rápido.
$: n("0 2 4 7 4 2 0 2".add("<0 -2 -4 -3>")).scale("A3:minor")
  .fast("<2!56 4!8>")
  .s("sawtooth").lpf(sine.range(600, 4000).slow(16)).lpq(4)
  .decay(.2).sustain(.1).delay(.4).room(.6).gain(.3)
  .mask("<0!16 1!48>")._pianoroll()

// COLCHÓN: siempre, es el aire.
$: note("<[a3,c4,e4] [f3,a3,c4] [d3,f3,a3] [e3,g#3,b3]>")
  .s("sawtooth").attack(1).release(2).lpf(1400).room(.9).gain(.2)

// PIANO: entra en el 24 y canta solo en el break.
$: note("<[e5 ~ c5 ~] [a4 ~ c5 ~] [f4 a4 d5 ~] [e5 ~ b4 ~]>")
  .s("piano").velocity(.7).room(.8).gain(.9)
  .mask("<0!24 1!40>")

// SUBIDA del break: redoble que acelera y ruido blanco que se abre.
$: s("sd*<4 4 8 8 16 16 32 32>").bank("RolandTR909")
  .gain(saw.range(.2, .8).slow(8)).mask("<0!32 1!8 0!24>")
$: s("white*16").lpf(saw.range(300, 9000).slow(8)).decay(.1)
  .gain(.25).mask("<0!32 1!8 0!24>")

// LOCURA: línea ácida (filtro resonante que chilla), solo al final.
$: note("a2 a2 a3 a2 c3 a2 e3 g3").fast(2)
  .s("sawtooth").lpf(sine.range(300, 5000).fast(2)).lpq(18)
  .decay(.12).sustain(0).shape(.4).gain(.45)
  .mask("<0!56 1!8>")

// VIDA EXTRA (1-UP de Super Mario), una octava arriba y a toda leche, en los SUBIDONES:
// Último compás antes del drop: tartamudea «mi-sol» cada vez más rápido (x2, x2, x4) y remata la frase entera.
$: note("[e6 g6]*2 [e6 g6]*2 [e6 g6]*4 [e6 g6 e7 c7 d7 g7]")
  .s("square").decay(.09).sustain(0).gain(.35)
  .mask("<0!39 1 0!15 1 0!8>")
// ...y al caer el drop (y la locura), la frase entera de golpe.
$: note("[e6 g6 e7 c7 d7 g7] ~ ~ ~")
  .s("square").decay(.09).sustain(0).delay(.3).delayfeedback(.4).gain(.35)
  .mask("<0!40 1 0!15 1 0!7>")

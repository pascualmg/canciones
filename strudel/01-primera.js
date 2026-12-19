// «Primera» — Cecilio, 19-dic-2026. Techno melódico en La menor, 124 BPM.
// Ctrl+Enter = suena / actualiza · Ctrl+. = para. Toca los números y vuelve a Ctrl+Enter.
setcpm(124/4)

// BOMBO 909: uno por tiempo. El suelo de todo.
$: s("bd*4").bank("RolandTR909").gain(1.1)

// CHARLES: cerrado a contratiempo y abierto en el «y».
$: s("~ hh ~ oh").bank("RolandTR909").gain(.55)

// PALMADA en el 2 y el 4.
$: s("~ cp").bank("RolandTR909").room(.3).gain(.6)

// BAJO galopante (rollo Massano): suena entre bombos. Arrastra el filtro.
$: note("<a1 f1 d1 e1>").struct("~ x x x")
  .s("sawtooth").lpf(slider(700, 200, 2500)).lpq(6)
  .decay(.15).sustain(0).gain(.8)

// ARPEGIO que se va abriendo solo (el filtro sube y baja cada 16 compases).
$: n("0 2 4 7 4 2 0 2".add("<0 -2 -4 -3>")).scale("A3:minor").fast(2)
  .s("sawtooth").lpf(sine.range(600, 4000).slow(16)).lpq(4)
  .decay(.2).sustain(.1).delay(.4).room(.6).gain(.3)

// COLCHÓN: los acordes Lam – Fa – Rem – Mi, con mucha reverb.
$: note("<[a3,c4,e4] [f3,a3,c4] [d3,f3,a3] [e3,g#3,b3]>")
  .s("sawtooth").attack(1).release(2).lpf(1400).room(.9).gain(.2)

// PIANO: la melodía que canta por encima (rollo Uematsu), con mucha sala.
$: note("<[e5 ~ c5 ~] [a4 ~ c5 ~] [f4 a4 d5 ~] [e5 ~ b4 ~]>")
  .s("piano").velocity(.7).room(.8).gain(.9)

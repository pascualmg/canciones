// NO MIRES ABAJO
// Punk rock / post-hardcore con guitarras, en la onda de Billy Talent («Afraid of Heights»).
// Musica: Pascual. A los mandos: Cecilio. 19-dic-2026
// La Menor, 150 BPM, como la original. Acordes: Lam - Fa - Do - Sol.
// La idea: subir y no mirar abajo. La guitarra solista siempre sube, y el ultimo estribillo
// sube un tono entero (a Si menor).
// Mira los dibujos: las rayitas del piano roll son las notas de las guitarras solistas
// (arriba = mas aguda); los cuadritos, los golpes de la bateria; la onda, el bajo.
//
//  0-3   la guitarra solista sola, con su eco, subiendo
//  4-11  entra la banda entera
//  12-19 ESTROFA: guitarras apagadas con la palma (chug chug), bajo y bateria
//  20-23 PRE: acordes a cada golpe y la caja que se acelera
//  24-31 ESTRIBILLO: guitarras abiertas, platos y la melodia arriba
//  32-39 ESTROFA 2 / 40-43 PRE / 44-51 ESTRIBILLO 2
//  52-58 EL BORDE: medio tiempo, golpes secos con huecos
//  59    silencio: el salto
//  60-63 EN EL AIRE: solo la guitarra solista
//  64-75 ESTRIBILLO FINAL, un tono mas alto
//  76-79 el ultimo acorde, sonando hasta apagarse
setcpm(150/4)

const tono = "<0!64 2!16>"   // +2 semitonos en el estribillo final
const acordes = "<[a2,e3,a3] [f2,c3,f3] [c3,g3,c4] [g2,d3,g3]>"   // quintas: Lam Fa Do Sol

// GUITARRA SOLISTA: arpegio que sube, con eco (intro, en el aire y final)
$: n("[0 2 4 7 9 11 14 16]".add("<0 -2 2 -1>")).scale("A4:minor").transpose(tono)
  .s("gm_overdriven_guitar").delay(.35).delaytime(.2).delayfeedback(.45).room(.3).gain(.55)
  .mask("<1!4 0!56 1!4 0!12 1!4>")._pianoroll()

// GUITARRAS RITMICAS en estrofa: apagadas con la palma, a corcheas
$: note(acordes.add(tono)).struct("x*8")
  .s("gm_distortion_guitar").decay(.12).sustain(0).gain(.7)
  .mask("<0!12 1!8 0!12 1!8 0!40>")

// GUITARRAS en el pre: un acorde por golpe, cada vez mas fuerte
$: note(acordes).struct("x*4")
  .s("gm_distortion_guitar").clip(1).gain(saw.range(.45, .8).slow(4))
  .mask("<0!20 1!4 0!16 1!4 0!36>")

// GUITARRAS ABIERTAS en intro y estribillos: rasgueo que suena
$: note(acordes.add(tono)).struct("x ~ x x ~ x x ~")
  .s("gm_distortion_guitar").clip(1.5).room(.2).gain(.7)
  .mask("<0!4 1!8 0!12 1!8 0!12 1!8 0!12 1!12 0!4>")

// MELODIA del estribillo (donde iria la voz): cada frase sube un poco mas
$: n("<[4 ~ 5 7] [7 ~ 8 9] [9 ~ 11 ~] [11 ~ 12 14]>").scale("A4:minor").transpose(tono)
  .s("gm_overdriven_guitar").clip(1).delay(.25).delaytime(.2).room(.4).gain(.6)
  .mask("<0!24 1!8 0!12 1!8 0!12 1!12 0!4>")._pianoroll()

// BAJO: la nota raiz a corcheas, empujando
$: note("<a1 f1 c2 g1>".add(tono)).struct("x*8")
  .s("gm_electric_bass_pick").decay(.2).sustain(.3).gain(.9)
  .mask("<0!4 1!55 0!5 1!12 0!4>")._scope()

// BATERIA de estrofa: bombo y caja de rock, charles a corcheas
$: s("bd ~ sd ~ bd bd sd ~, hh*8").bank("RolandTR909").gain(.85)
  .mask("<0!12 1!8 0!12 1!8 0!40>")._punchcard()

// BATERIA del pre: la caja que se acelera, y un redoble de toms al final
$: s("<[bd sd bd sd] [bd sd bd sd] [sd*8] [sd sd lt lt mt mt ht ht]>, hh*4").bank("RolandTR909").gain(.85)
  .mask("<0!20 1!4 0!16 1!4 0!36>")._punchcard()

// BATERIA de intro y estribillos: platos abiertos, crash al empezar cada vuelta
$: s("bd ~ sd ~ bd bd sd ~, oh*8, <cr ~ ~ ~>").bank("RolandTR909").gain(.85)
  .mask("<0!4 1!8 0!12 1!8 0!12 1!8 0!12 1!12 0!4>")._punchcard()

// EL BORDE: medio tiempo, todo a la vez y con huecos
$: stack(
  note("<[a2,e3,a3] [f2,c3,f3]>").struct("x ~ ~ x ~ ~ x ~ ~ ~ x ~ x x ~ ~").s("gm_distortion_guitar").decay(.15).sustain(0).gain(.8),
  s("bd ~ ~ bd ~ ~ bd ~ ~ ~ bd ~ bd bd ~ ~, ~ ~ sd ~, cr ~ ~ ~").bank("RolandTR909").gain(.9)
).mask("<0!52 1!7 0!21>")._punchcard()
// ...y en el 59, nada: el salto

// EL ULTIMO ACORDE (ya en Si menor), sonando hasta apagarse
$: note("[b2,f#3,b3,d4]").s("gm_distortion_guitar").clip(4).room(.5).gain(.7)
  .mask("<0!76 1 0!3>")

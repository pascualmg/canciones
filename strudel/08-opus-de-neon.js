// OPUS DE NEON (version Strudel, para verla en el navegador)
// Musica: Pascual. A los mandos: Cecilio. 20-dic-2026. Titulo provisional.
// La original esta en tidal/opus-de-neon.tidal (Haskell). Esto es la misma cancion traducida a
// JavaScript: Strudel es el hermano de Tidal para el navegador. Los sonidos son los de Strudel.
// Fa menor, 124 BPM, 128 compases. Un arpegio que no para y todo crece a su alrededor.
//   0-7 arpegio solo · 8 bajo · 16 bombo · 24 charles · 32 palmas y colchon · 40 melodia A
//   56 el arpegio dobla y responde la melodia B · 64 EL CORTE · 72 LA SUBIDA
//   80-111 LA EXPLOSION (con el Do mayor de la menor armonica) · 112-127 se apagan las luces
setcpm(124/4)

const acordes = "<0 -2 2 -1>"            // Fam Reb Lab Mib
const acordesB = "<0 -2 -1 -3>"          // Fam Reb Mib Do
const escalasB = (raiz) => mini('<' + raiz + ':minor ' + raiz + ':minor ' + raiz + ':minor ' + raiz + ':harmonic:minor>')
const arpegio = "0 2 4 7 4 2 4 9"
const arpegioDoble = "0 2 4 7 4 2 4 9 0 2 4 7 11 9 7 4"

// EL FILTRO: una funcion del tiempo (igual que en Haskell)
const filtro = signal(c =>
  c < 64 ? 350 + c / 64 * 6000 :
  c < 72 ? 500 :
  c < 80 ? 500 + (c - 72) / 8 * 7500 :
  c < 112 ? 8000 :
  Math.max(300, 8000 - (c - 112) / 16 * 7700))

// EL BOMBEO: el volumen cae en cada tiempo y vuelve a subir
const bombeo = (g) => saw.fast(4).range(.3, 1).mul(g)

const neon = (p) => p.s("square").lpf(filtro).lpq(4).decay(.15).sustain(0)
  .delay(.4).delaytime(.375).delayfeedback(.45).room(.3)

// EL ARPEGIO
$: neon(n(arpegio.add(acordes)).scale("F4:minor")).gain(.5)
  .mask("<1!56 0!8 1!16 0!48>")._pianoroll()
$: neon(n(arpegioDoble.add(acordesB)).scale(escalasB('F4'))).gain(.45)
  .mask("<0!56 1!8 0!16 1!48>")._pianoroll()
$: neon(n(arpegioDoble.add(acordesB)).scale(escalasB('F5'))).off(1/16, x => x).gain(.22).pan(.7)
  .mask("<0!80 1!32 0!16>")

// EL BAJO, bombeando
$: n("~ 0 0 0 ~ 0 0 0".add(acordes)).scale("F2:minor").s("supersaw").decay(.12).sustain(0).lpf(700)
  .gain(bombeo(.9)).mask("<0!8 1!56 0!64>")._scope()
$: n("~ 0 0 0 ~ 0 0 0".add(acordesB)).scale(escalasB('F2')).s("supersaw").decay(.12).sustain(0).lpf(800)
  .gain(bombeo(.9)).mask("<0!80 1!32 0!16>")

// EL COLCHON, bombeando
$: n("[0,2,4]*16".add(acordes)).scale("F3:minor").s("supersaw").decay(.14).sustain(0).lpf(1500)
  .room(.5).gain(bombeo(.45)).mask("<0!32 1!48 0!48>")
$: n("[0,2,4]*16".add(acordesB)).scale(escalasB('F3')).s("supersaw").decay(.14).sustain(0)
  .lpf(signal(c => c < 112 ? 2200 : Math.max(300, 2200 - (c - 112) / 16 * 1900)))
  .room(.5).gain(bombeo(.45)).mask("<0!80 1!48>")

// LA MELODIA A (en el corte, sola y en una sala enorme)
$: n("<[4 ~ ~ 2] [4 ~ 7 ~] [9 ~ ~ 7] [4 ~ 2 ~]>".add(acordes)).scale("F5:minor").s("sawtooth")
  .lpf(4000).attack(.02).release(.4).delay(.35).delaytime(.375).delayfeedback(.4)
  .room(signal(c => c >= 64 && c < 72 ? .9 : .4)).size(.95).gain(.4)
  .mask("<0!40 1!32 0!56>")._pianoroll()
$: n("<[4 ~ ~ 2] [4 ~ 7 ~] [9 ~ ~ 7] [4 ~ 2 ~]>".add(acordesB)).scale(escalasB('F5')).s("sawtooth")
  .lpf(5000).attack(.02).release(.4).delay(.35).delaytime(.375).delayfeedback(.4).room(.4).gain(.4)
  .mask("<0!80 1!32 0!16>")._pianoroll()

// LA MELODIA B, la que responde
$: n("<[~ 11 ~ 9] [~ 7 ~ ~] [~ 9 ~ 11] [~ 6 ~ ~]>".add(acordes)).scale("F5:minor").s("square")
  .lpf(3000).decay(.3).sustain(0).pan(.3).room(.4).gain(.3).mask("<0!56 1!8 0!64>")
$: n("<[~ 11 ~ 9] [~ 7 ~ ~] [~ 9 ~ 11] [~ 6 ~ ~]>".add(acordesB)).scale(escalasB('F5')).s("square")
  .lpf(3500).decay(.3).sustain(0).pan(.3).room(.4).gain(.3).mask("<0!88 1!24 0!16>")

// LA BATERIA
$: s("bd*4").bank("RolandTR909").gain(1).mask("<0!16 1!48 0!16 1!40 0!8>")._punchcard()
$: s("~ hh ~ hh ~ hh ~ hh").bank("RolandTR909").sometimesBy(.25, x => x.ply(2)).gain(.7).pan(.6)
  .mask("<0!24 1!40 0!16 1!32 0!16>")
$: s("~ oh ~ oh").bank("RolandTR909").gain(.6).pan(.4).mask("<0!80 1!32 0!16>")
$: s("~ cp ~ cp").bank("RolandTR909").room(.4).gain(.8).mask("<0!32 1!32 0!16 1!32 0!16>")

// LA SUBIDA: redoble que se acelera y ruido que sube
$: s("sd*<4 4 8 8 16 16 32 32>").bank("RolandTR909").gain(saw.slow(8).range(.5, 1))
  .mask("<0!72 1!8 0!48>")
$: s("white*16").decay(.05).sustain(0).lpf(saw.slow(8).range(300, 9000)).gain(saw.slow(8).range(.1, .5))
  .mask("<0!72 1!8 0!48>")

// LA EXPLOSION: platillo y golpe grave (80 y 96)
$: s("[cr, bd]").bank("RolandTR909").gain(1.1).mask("<0!80 1 0!15 1 0!31>")

// LAS CHISPAS DE NEON
$: n(irand(8).segment(16)).scale("F6:minor").s("triangle").degradeBy(.55).decay(.05).sustain(0)
  .pan(rand).delay(.4).delaytime(.1875).delayfeedback(.4).gain(.3).mask("<0!96 1!16 0!16>")

// De POKE a play. La cancion del post: de no saber que musica te gusta a componerla en codigo.
// Pascual compone, Cecilio a los mandos. 19-dic-2026. 64 compases y vuelve a empezar:
//  0-7   DUDA: notas sueltas de chip de Commodore, sin ritmo, como quien no sabe que busca
//  8-15  CATAS: trozos de generos que se cortan de golpe (jungle, punk, hip hop... techno)
//  16-31 DESCUBRIMIENTO: el pulso recto, el bajo, el colchon. Esto si.
//  32-47 COMPONER: vuelve el chip del Commodore, pero ahora sobre el techno
//  48-63 TODO JUNTO, con una vida extra de regalo al entrar
setcpm(126/4)
const grados = "<0 -2 -4 -3 0 2 -1 -3>"

// DUDA: un chip que pita al azar, sin compas
$: n(irand(12).segment(4)).scale("C4:major").degradeBy(.5)
  .s("triangle").decay(.2).sustain(0).delay(.5).delayfeedback(.6).room(.6).gain(.4)
  .mask("<1!8 0!56>")

// CATAS: jungle (8-9), punk (10-11), hip hop (12-13), y un amago de techno (14-15)
$: s("bd ~ sd ~ ~ bd sd ~, hh*16").bank("RolandTR909").fast(2).gain(.7).mask("<0!8 1!2 0!54>")
$: stack(s("bd sd bd sd, hh*8").bank("RolandTR909").fast(2),
         note("<[a2,e3,a3]!3 [g2,d3,g3]>").struct("x*8").s("sawtooth").shape(.6).lpf(2500).decay(.1).sustain(.3))
  .gain(.6).mask("<0!10 1!2 0!52>")
$: s("bd ~ ~ bd ~ ~ sd ~, ~ hh ~ hh").bank("RolandTR808").gain(.8).mask("<0!12 1!2 0!50>")
$: s("bd*4").bank("RolandTR909").lpf(600).gain(.8).mask("<0!14 1!2 0!48>")

// DESCUBRIMIENTO y lo que sigue: el pulso recto
$: s("bd*4").bank("RolandTR909").gain(1.1).mask("<0!16 1!48>")
$: s("~ hh ~ oh, ~ cp").bank("RolandTR909").gain(.5).mask("<0!20 1!44>")
$: n("~ 0 0 0".add(grados)).scale("A1:minor")
  .s("sawtooth").lpf(slider(600, 200, 2500)).lpq(7).decay(.13).sustain(0).gain(.8)
  .mask("<0!16 1!48>")
$: note("<[a3,c4,e4] [f3,a3,c4] [d3,f3,a3] [e3,g#3,b3] [a3,c4,e4] [c4,e4,g4] [g3,b3,d4] [e3,g#3,b3]>")
  .s("sawtooth").attack(.8).release(2).lpf(perlin.range(500, 2200).slow(8)).room(.9).gain(.18)
  .mask("<0!16 1!48>")

// COMPONER: el truco del Commodore para hacer acordes con una sola voz,
// un arpegio rapidisimo (asi sonaban los juegos de 8 bits), ahora encima del techno
$: n("[0 2 4 7]*4".add(grados)).scale("A4:minor")
  .s("square").decay(.05).sustain(.15).lpf(perlin.range(1500, 6000).slow(4))
  .pan(sine.slow(4)).gain(.22).mask("<0!32 1!32>")._pianoroll()
// y una melodia de chip que canta
$: note("<[e5 ~ c5 ~] [a4 ~ c5 d5] [f5 ~ e5 d5] [e5 ~ b4 ~] [e5 g5 e5 c5] [g4 ~ e5 ~] [d5 ~ b4 g4] [e5 ~ ~ ~]>")
  .s("square").decay(.15).sustain(.2).delay(.3).room(.4).gain(.3).mask("<0!36 1!28>")

// TODO JUNTO: la vida extra de regalo al entrar
$: note("[e6 g6 e7 c7 d7 g7] ~ ~ ~").s("square").decay(.09).sustain(0)
  .delay(.3).delayfeedback(.4).gain(.35).mask("<0!48 1 0!15>")
$: s("[~ lt]*2, hh*16").bank("RolandTR909").degradeBy(.3).gain(.35).mask("<0!48 1!16>")
$: note("<[e5 ~ c5 ~] [a4 ~ c5 ~] [f4 a4 d5 ~] [e5 ~ b4 ~] [e5 ~ c5 a4] [g4 ~ e5 ~] [d5 ~ b4 g4] [e5 ~ ~ ~]>")
  .s("piano").velocity(.7).room(.8).gain(.8).mask("<0!48 1!16>")

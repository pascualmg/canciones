// Vida mutante, version oscura. Pascual compone, Cecilio a los mandos. 19-dic-2026
// 138 BPM, La frigio (la escala mas oscura: el si bemol da miedo).
setcpm(138/4)
const grados = "<0 -2 -4 -3 0 1 -1 -3>"

// BOMBO grave, mas duro
$: s("bd*4").bank("RolandTR909").lpf(700).shape(.3).gain(1.2)

// SUB-BAJO rodando en semicorcheas, sigue los acordes
$: n("~ 0 0 0".add(grados)).scale("A1:phrygian")
  .s("sawtooth").lpf(perlin.range(150, 500).slow(4)).lpq(8)
  .decay(.12).sustain(0).gain(.85)

// PERCUSION grave: toms y rim que a veces faltan
$: s("[~ lt]*2, ~ ~ rim ~, hh*8").bank("RolandTR909")
  .degradeBy(.35).lpf(2000).room(.3).gain(.45)

// LA VIDA EXTRA al frente: el 1-UP en frigio, armonizado y mutando
// iter rota la frase, a veces sube una tercera, eco a la quinta
$: n("4 6 11 9 10 13 ~ ~".add(grados)
     .sometimesBy(.3, x => x.add(2))
     .off(3/16, x => x.add(4)))
  .scale("A3:phrygian").iter(4)
  .s("square").decay(.1).sustain(0)
  .lpf(perlin.range(700, 4000).slow(4)).lpq(6)
  .delay(.35).delayfeedback(.5).room(.5).gain(.4)
  ._pianoroll()

// SONIDO DESCONOCIDO: campana metalica FM con proporcion inarmonica,
// notas sueltas al azar de la escala, como un bicho que habla
$: n("<0 ~ 7 ~> ~ <3 5> ~".add(grados)).scale("A2:phrygian")
  .degradeBy(.4)
  .s("sine").fm(perlin.range(2, 9).slow(3)).fmh(1.414)
  .decay(.6).sustain(0).vowel("<a o e u>")
  .pan(rand).room(.8).delay(.5).gain(.35)

// FONDO que respira y no se repite
$: note("<[a2,e3,c4] [f2,c3,a3] [d2,a2,f3] [e2,b2,g3] [a2,e3,c4] [bb2,f3,d4] [g2,d3,bb3] [e2,b2,g3]>")
  .s("sawtooth").attack(.6).release(2)
  .lpf(perlin.range(300, 1800).slow(8)).lpq(perlin.range(2, 10).slow(5))
  .pan(sine.slow(7)).room(.9).gain(.16)

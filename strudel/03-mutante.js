// «Vida mutante» — Pascual (compone) y Cecilio (a los mandos), 19-dic-2026.
// Abajo solo graves. Encima, el 1-UP de Mario convertido en tema: sigue los acordes
// y va mutando (se reordena, sube terceras, se dobla en eco), parecido pero nunca igual.
setcpm(122/4)

// Progresión de 8 compases: Lam Fa Rem Mi Lam Do Sol Mi (el fondo ya no se repite cada 4).
const grados = "<0 -2 -4 -3 0 2 -1 -3>"

// BOMBO grave y redondo.
$: s("bd*4").bank("RolandTR909").lpf(900).gain(1.2)

// SUB-BAJO: sinusoide entre bombos, sigue los acordes.
$: n("~ 0 ~ 0".add(grados)).scale("A1:minor")
  .s("sine").decay(.25).sustain(.3).gain(.9)

// PERCUSIÓN GRAVE: toms y rim que a veces faltan (nunca suena igual dos veces).
$: s("[~ lt]*2, ~ ~ rim ~").bank("RolandTR909")
  .degradeBy(.35).lpf(1500).room(.3).gain(.5)

// EL TEMA: el 1-UP (mi sol mi' do' re' sol') en grados de La menor.
//  .add(grados)        → se armoniza con cada acorde
//  .iter(4)            → cada compás empieza por otro trozo de la frase
//  .sometimesBy(.3,…)  → a veces una nota sube una tercera
//  .off(3/16,…)        → eco armónico a la quinta
$: n("4 6 11 9 10 13 ~ ~".add(grados)).scale("A4:minor")
  .iter(4)
  .sometimesBy(.3, x => x.add(2))
  .off(3/16, x => x.add(4).gain(.15))
  .s("square").decay(.12).sustain(0)
  .lpf(perlin.range(900, 5000).slow(4))
  .delay(.35).delayfeedback(.45).room(.5).gain(.3)
  ._pianoroll()

// FONDO que respira: acordes cuyo filtro, resonancia y lado cambian solos.
$: note("<[a2,e3,c4] [f2,c3,a3] [d2,a2,f3] [e2,b2,g#3] [a2,e3,c4] [c3,g3,e4] [g2,d3,b3] [e2,b2,g#3]>")
  .s("sawtooth").attack(.6).release(2)
  .lpf(perlin.range(400, 2600).slow(8)).lpq(perlin.range(2, 10).slow(5))
  .pan(sine.slow(7)).room(.9).gain(.18)

// PUNK CONTRA TECHNO OSCURO (versión Strudel, para tocarla en el navegador)
// Música: Pascual. A los mandos: Cecilio. 20-dic-2026. El primer directo en Twitch.
// La original está en tidal/directo-punk-techno.tidal (Haskell), con guitarras General MIDI y los sintes de Surge XT.
// Esta es una versión aproximada: las guitarras son las General MIDI que trae Strudel (gm_...) y la batería, la 909.
// 140 BPM, Mi menor, 96 compases por vuelta.
//    0-7 INTRO · 8-23 TECNO · 24-39 PUNK (verso con palma apagada, estribillo abierto) · 40-47 SUBIDA
//   48-63 CHOQUE (guitarras punk sobre el bombo del techno) · 64-71 RUPTURA · 72-79 SUBIDA · 80-95 FINAL
//
// Igual que en Haskell, cada trozo es una LISTA DE CAPAS CON NOMBRE, y se combinan con funciones:
// (En Strudel, las comillas dobles son patrones; las simples, texto normal de JavaScript.)
//   toca(t) · quita(nombres, t) · solo(nombres, t) · alto(t) · subida(t) · en(a, b, t) · [...a, ...b]
setcpm(140 / 4)

const total = 96
const toca = (t) => stack(...t.map(([, p]) => p))
const quita = (ns, t) => t.filter(([k]) => !ns.includes(k))
const solo = (ns, t) => t.filter(([k]) => ns.includes(k))
const alto = (t) => t.map(([k, p]) => [k + '-alto', p.transpose(12)])
const tramo = (a, b) => mini('<' + Array.from({ length: total }, (_, i) => (i >= a && i < b ? 1 : 0)).join(' ') + '>')
const en = (a, b, t) => toca(t).late(a).mask(tramo(a, b))

const prog = "<0 -2 -4 -3>"            // Mi menor, Do, La menor, Si
const mi = (escala, p) => n(p).scale(escala)       // mi("E2:minor", ...): Mi menor desde esa octava
const guitarra = (p, sonido, g = .55) => p.s(sonido).gain(g).lpf(5000)

// INTRO: la nave a oscuras
const intro = [
  ['bombo',   s("bd*4").bank("RolandTR909").lpf(300).gain(.9).mask("<0!4 1!4>")],
  ['colchon', mi("E3:minor", "[0,2,4]".add(prog)).s("sawtooth").lpf(900).attack(.4).release(1.2).room(.6).gain(.25)],
  ['acople',  guitarra(mi("E4:minor", "<4 ~ 2 ~>"), "gm_guitar_harmonics", .5).release(3).room(.7)],
  ['voz',     s("white").slow(2).decay(.6).sustain(0).bpf(sine.slow(8).range(400, 2000)).bpq(12).room(.9).gain(.4)],
]

// TECNO: la nave
const tecno = [
  ['bombo',     s("bd*4").bank("RolandTR909").gain(1.1).distort(1)],
  ['palmas',    s("~ cp ~ cp").bank("RolandTR909").room(.3).gain(.6)],
  ['charles',   s("~ hh ~ hh ~ hh ~ hh").bank("RolandTR909").gain(.6)],
  ['ruido',     s("hh*16").bank("RolandTR909").hpf(7000).gain(sine.fast(2).range(.2, .4))],
  ['bajo',      mi("E1:minor", "[~ 0 0 0]*4".add(prog)).s("sawtooth").lpf(500).lpq(6).decay(.12).sustain(0).gain(.8)],
  ['arpegio',   mi("E5:minor", "<[0 3 7 3 0 3 8 3] [0 3 7 3 0 5 8 7]>".add(prog)).s("square")
                  .lpf(sine.slow(8).range(600, 4000)).lpq(10).decay(.08).sustain(0).gain(.3).mask("<0!4 1!12>")],
  ['industria', s("~ ~ ~ ~ ~ ~ metal ~").sometimesBy(.4, x => x.speed(.5)).room(.4).gain(.5)],
]

// PUNK: la banda. Verso (compases 0-7) con la palma apagando las cuerdas; estribillo (8-15) abierto
const punk = [
  ['bombo',     s("bd ~ ~ ~ bd ~ bd ~").bank("RolandTR909").gain(1)],
  ['caja',      s("~ ~ sd ~ ~ ~ sd ~").bank("RolandTR909").room(.2).gain(.9)],
  ['charles',   s("hh*8").bank("RolandTR909").gain(.55).mask("<1!8 0!8>")],
  ['platos',    s("cr*4").bank("RolandTR909").gain(.45).cut(1).mask("<0!8 1!8>")],
  ['apagada',   guitarra(mi("E2:minor", "[0,4]*8".add(prog)), "gm_electric_guitar_muted", .7).mask("<1!8 0!8>")],
  ['guitarra',  guitarra(mi("E2:minor", "[0,4]*8".add(prog)), "gm_distortion_guitar").mask("<0!8 1!8>")],
  ['guitarra2', guitarra(mi("E3:minor", "[0,4] ~ [0,4] ~ [0,4] [0,4] ~ [0,4]".add(prog)), "gm_overdriven_guitar", .4).mask("<0!8 1!8>")],
  ['bajogm',    mi("E1:minor", "0*8".add(prog)).s("gm_electric_bass_pick").gain(.8)],
  ['melodia',   mi("E5:minor", "<[4 4 4 ~ 4 5 4 2] [0 0 0 ~ 0 2 4 ~] [4 4 4 ~ 4 5 7 5] [4 ~ 2 ~ 0 ~ ~ ~]>").s("sawtooth")
                  .lpf(3000).decay(.2).sustain(.4).gain(.35).mask("<0!8 1!8>")],
  ['grito',     s("~ ~ ~ ~ ~ ~ [white white] ~").decay(.1).sustain(0).hpf(1500).crush(4).gain(.4).mask("<0!8 1!8>")],
]

// LA SUBIDA: lo que haya, sin bombo ni caja, más un redoble que se acelera y guitarras que trepan
const subida = (t) => [...quita(['bombo', 'caja', 'palmas'], t),
  ['redoble', s("<[sd*4]!2 [sd*8]!2 [sd*16]!3 [sd*16 ~]>").bank("RolandTR909").gain(saw.slow(8).range(.4, 1))],
  ['trepa',   guitarra(mi("E3:minor", "[0,4]*16".add("<0 1 2 3 4 5 6 7>")), "gm_distortion_guitar", .45)],
]

// EL CHOQUE: las guitarras y la melodía del punk sobre el pulso y el bajo del tecno
const choque = [...quita(['bombo', 'caja', 'charles', 'bajogm'], punk), ...solo(['bombo', 'palmas', 'bajo', 'ruido'], tecno)]
const ruptura = [...quita(['bombo'], intro), ['caja', s("~ ~ ~ sd").bank("RolandTR909").room(.9).size(.9).gain(.6)]]
const final = [...choque, ...alto(solo(['melodia'], punk))]

// EL SET: la partitura entera
$: stack(
  en(0, 8, intro),
  en(8, 24, tecno),
  en(24, 40, punk),
  en(40, 48, subida(punk)),
  en(48, 64, choque),
  en(64, 72, ruptura),
  en(72, 80, subida(choque)),
  en(80, 96, final))

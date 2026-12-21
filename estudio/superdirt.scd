// superdirt.scd: arranca scsynth y SuperDirt con las muestras de Dirt-Samples y las del proyecto.
// Lo lanza el estudio (nix run .#dev, en el panel; nix run .#test, contra un JACK de mentira). Nix pone las dos rutas
// del store de abajo; lo demás llega por el entorno:
//   ESTUDIO_PUERTO           el puerto de SuperDirt, el que usa Tidal (57120 si no se dice)
//   ESTUDIO_PUERTO_SCSYNTH   el de scsynth (57110 si no se dice)
//   ESTUDIO_SC_JACK          el nombre del cliente de JACK (SuperCollider si no se dice; el plato b, SuperCollider-b)
//   ESTUDIO_MUESTRAS         la carpeta de muestras del proyecto: <carpeta>/<nombre>/*.wav (samples/ del proyecto)
//   ESTUDIO_COMPROBAR        si existe: toca una nota de superpiano (MdaPiano, de sc3-plugins), dice
//                            «estudio: comprobado» y sale. Es nix run .#test.
//   ESTUDIO_INSTRUMENTOS     el fichero de instrumentos (las capas de Surge XT): cada capa, un puerto MIDI (outN) y un
//                            instrumento de SuperDirt con su nombre; y «surge», que elige el puerto por # midichan.
//
// Las salidas: la orbit 0 y las demás, a los canales 1-2; la orbit 1 (el bombo), a los 3-4, que el rack lleva también
// al sidechain de los compresores.
(
var puerto = ("ESTUDIO_PUERTO".getenv ? "57120").asInteger;
var puertoScsynth = ("ESTUDIO_PUERTO_SCSYNTH".getenv ? "57110").asInteger;
var muestras = "ESTUDIO_MUESTRAS".getenv;
var comprobar = "ESTUDIO_COMPROBAR".getenv.notNil;

// Un servidor propio en su puerto: con el de por defecto, sclang se conectaría a un scsynth que ya esté sonando.
Server.default = Server(\estudio, NetAddr("127.0.0.1", puertoScsynth));
s = Server.default;
// Los UGens de sc3-plugins (MdaPiano, SwitchDelay…): scsynth no los encuentra solo, aunque el envoltorio exporte
// SC_PLUGIN_DIR. Sin esto: «UGen 'MdaPiano' not installed» y superpiano no suena.
s.options.ugenPluginsPath = ["@plugins@"];
// Su nombre en JACK: con dos estudios a la vez, cada uno el suyo (los cables del rack lo buscan por él).
"ESTUDIO_SC_JACK".getenv !? { |n| s.options.device = n };
// La frecuencia: 96 kHz (ESTUDIO_TASA; 0, la que tenga el audio). A 48 kHz, los sintes saturados (supersaw, shape,
// crush) doblan sus armónicos altos por debajo de 24 kHz y se oyen (aliasing). Ojo: con JACK (el de PipeWire, o uno
// de verdad) scsynth no la elige, va a la del servidor: por eso superdirt.sh se la pide a PipeWire, y al arrancar se
// dice la que ha salido.
~tasa = ("ESTUDIO_TASA".getenv ? "96000").asInteger;
if(~tasa > 0) { s.options.sampleRate = ~tasa };
s.options.numBuffers = 1024 * 256;
s.options.memSize = 8192 * 32;
s.options.maxNodes = 1024 * 32;
s.options.numOutputBusChannels = 4;
s.options.numInputBusChannels = 2;
s.latency = 0.3;
s.waitForBoot {
  // La de verdad: la que mide scsynth (actualSampleRate) al segundo de arrancar, a la estándar más cercana. La nominal
  // no vale: con el JACK de PipeWire, un cliente nuevo oye primero la de los ajustes y luego se corrige a la del grafo.
  1.5.wait;
  ~medida = s.actualSampleRate;
  if(~medida.isNil or: { ~medida <= 0 }) { ~medida = s.sampleRate ? 0 };
  ~real = [44100, 48000, 88200, 96000, 176400, 192000].minItem { |r| (r - ~medida).abs };
  ("estudio: scsynth a " ++ ~real ++ " Hz").postln;
  if(~tasa > 0 and: { ~real != ~tasa }) {
    ("estudio: AVISO: se pedían " ++ ~tasa ++ " Hz y el audio va a " ++ ~real
      ++ ": otra cosa sonando tenía cogido el audio a esa. Para ir a " ++ ~tasa
      ++ ", para el estudio entero y lo demás que suene, y vuelve a levantarlo").postln;
  };
  ~dirt = SuperDirt(2, s);
  ~dirt.loadSoundFiles("@dirtSamples@/*");
  if(muestras.notNil and: { File.exists(muestras) }) {
    ~dirt.loadSoundFiles(muestras +/+ "*");
    ("estudio: muestras del proyecto: " ++ PathName(muestras).folders.collect(_.folderName).join(" ")).postln;
  };
  s.sync;
  ~dirt.start(puerto, [0, 2] ++ (0 ! 10));
  // El compás que suena: en cada compás nuevo, «ciclo cps latencia» a ESTUDIO_COMPAS (suena a la hora del fichero
  // más la latencia). Lo leen el pane del compás de nix run .#ide y nix run .#grabar (para parar tras el último). Un
  // ciclo es un compás.
  if("ESTUDIO_COMPAS".getenv.notNil) {
    var ultimo = nil, cuando = 0;
    ~dirt.receiveAction = { |e|
      var c = e[\cycle];
      // También si alguien ha borrado el fichero (.#grabar lo borra al empezar): si no, el compás 0 no se apuntaría.
      // Y si hace más de compás y medio que no se apunta nada: una canción que empieza (resetCycles) en el mismo
      // compás en que acabó la de antes (el 0, otra vez) también se apunta; si no, .#tocar --una-vez no la ve empezar.
      if(c.notNil and: { c.floor != ultimo or: { File.exists("ESTUDIO_COMPAS".getenv).not }
          or: { Main.elapsedTime - cuando > (1.5 / (e[\cps] ? 1).max(0.01)) } }) {
        ultimo = c.floor;
        cuando = Main.elapsedTime;
        File.use("ESTUDIO_COMPAS".getenv, "w", { |f| f.write("% % %\n".format(c, e[\cps] ? 0, e[\latency] ? 0)) });
      };
    };
  };
  // Las capas de Surge XT, por MIDI (ALSA): un puerto por capa. Sin ALSA (un contenedor), sin capas.
  if(File.exists("/dev/snd/seq") and: { "ESTUDIO_INSTRUMENTOS".getenv.notNil }) {
    var lineas = File.readAllString("ESTUDIO_INSTRUMENTOS".getenv).split($\n)
      .collect { |l| l.split($ ).reject(_.isEmpty) };
    var capas = lineas.select { |w| w.size > 2 and: { w[0] == "capa" } }.collect { |w| w[1].asSymbol };
    // Las capas de General MIDI (FluidSynth): todas por un puerto más, el último (midi:gm en cables), cada una por su
    // canal (0, 1, 2… sin el 9, el de la batería GM).
    var gms = lineas.select { |w| w.size > 2 and: { w[0] == "gm" } }.collect { |w| w[1].asSymbol };
    var salidas, gm;
    MIDIClient.init(0, capas.size + 1, verbose: false);
    salidas = capas.collect { |c, i| MIDIOut(i).latency_(0) };
    gm = MIDIOut(capas.size).latency_(0);
    capas.do { |c, i| ~dirt.soundLibrary.addMIDI(c, salidas[i]) };
    gms.do { |c, i| ~dirt.soundLibrary.addMIDI(c, gm, (midichan: if(i < 9) { i } { i + 1 })) };
    ~dirt.soundLibrary.addMIDI(\surge, salidas[0], (midiout: { salidas.clipAt(~midichan ? 0) }));
    // El patch de arranque de cada capa: lo pide el rack (rack.sh cables) al conectarla.
    OSCdef(\estudioPrograma, { |m| salidas[m[1]] !? { |o| o.program(0, m[2]) } }, '/estudio/programa');
    ("estudio: instrumentos por MIDI: " ++ capas.join(" ") ++ " (y surge, con # midichan)").postln;
    if(gms.notEmpty) { ("estudio: instrumentos General MIDI: " ++ gms.join(" ")).postln };
  };
  ("SuperDirt listo en " ++ puerto).postln;
  if(comprobar) {
    fork {
      Synth(\superpiano, [\out, 0, \freq, 440, \sustain, 0.3]);
      1.wait;
      s.sync;
      "estudio: comprobado".postln;
      s.quit;
      1.wait;
      0.exit;
    };
  };
};
)

// superdirt.scd: arranca scsynth y SuperDirt con las muestras de Dirt-Samples y las del proyecto.
// Lo lanza el estudio (nix run .#dev, en el panel; nix run .#test, contra un JACK de mentira). Nix pone las dos rutas
// del store de abajo; lo demás llega por el entorno:
//   ESTUDIO_PUERTO           el puerto de SuperDirt, el que usa Tidal (57120 si no se dice)
//   ESTUDIO_PUERTO_SCSYNTH   el de scsynth (57110 si no se dice)
//   ESTUDIO_MUESTRAS         la carpeta de muestras del proyecto: <carpeta>/<nombre>/*.wav (samples/ del proyecto)
//   ESTUDIO_COMPROBAR        si existe: toca una nota de superpiano (MdaPiano, de sc3-plugins), dice
//                            «estudio: comprobado» y sale. Es nix run .#test.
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
s.options.numBuffers = 1024 * 256;
s.options.memSize = 8192 * 32;
s.options.maxNodes = 1024 * 32;
s.options.numOutputBusChannels = 2;
s.options.numInputBusChannels = 2;
s.latency = 0.3;
s.waitForBoot {
  ~dirt = SuperDirt(2, s);
  ~dirt.loadSoundFiles("@dirtSamples@/*");
  if(muestras.notNil and: { File.exists(muestras) }) {
    ~dirt.loadSoundFiles(muestras +/+ "*");
    ("estudio: muestras del proyecto: " ++ PathName(muestras).folders.collect(_.folderName).join(" ")).postln;
  };
  s.sync;
  ~dirt.start(puerto, 0 ! 12);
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

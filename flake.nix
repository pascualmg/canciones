{
  # Un estudio de música en código: SuperCollider + SuperDirt + TidalCycles, todo fijado por Nix.
  #
  #   nix run .#dev                     el estudio a la vista: SuperDirt y Tidal en un panel de procesos
  #   nix run .#tocar -- X.tidal        manda una canción entera al Tidal del panel (--parar: silencio)
  #   nix run .#rec -- X.wav            graba lo que suena (Ctrl+C para parar)
  #   nix run .#check                   cada canción .tidal evalúa en ghci, sin sonar (los tests de las canciones)
  #   nix run .#test                    el estudio arranca contra un JACK de mentira, sin sonar
  #   nix run .#editor [-- X.tidal]     el editor: un Emacs con el aire de Doom, tidal-mode y los .el de herramientas/
  #                                     (F5 toca, F6 el bloque, F8 para, F1 ayuda; ESTUDIO_EVIL=0 sin teclas de vim)
  #   nix develop                       las herramientas: audacity, el piano virtual (piano), mixxx, ffmpeg…
  #   nix flake check                   las canciones evalúan y el estudio se construye
  #
  # El flake es autocontenido: solo depende de nixpkgs. Lo que se puede tocar sin reconstruir vive en estudio/.
  description = "Estudio de música en código: SuperCollider, SuperDirt y TidalCycles";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      # SuperCollider con JACK y PipeWire: solo Linux.
      sistemas = [ "x86_64-linux" "aarch64-linux" ];
      paraCada = f: nixpkgs.lib.genAttrs sistemas (s: f nixpkgs.legacyPackages.${s});
      lib = nixpkgs.lib;

      estudio = pkgs: rec {
        # SuperDirt y lo suyo, fijados por hash (sin el instalador de quarks, que clona en la home).
        superdirt = pkgs.fetchFromGitHub {
          owner = "musikinformatik";
          repo = "SuperDirt";
          rev = "v1.7.4";
          hash = "sha256-9qU9CHYAXbN1IE3xXDqGipuroifVaSVXj3c/cDfwM80=";
        };
        vowel = pkgs.fetchFromGitHub {
          owner = "supercollider-quarks";
          repo = "Vowel";
          rev = "ab59caa870201ecf2604b3efdd2196e21a8b5446";
          hash = "sha256-zfF6cvAGDNYWYsE8dOIo38b+dIymd17Pexg0HiPFbxM=";
        };
        dirtSamples = pkgs.fetchFromGitHub {
          owner = "tidalcycles";
          repo = "Dirt-Samples";
          rev = "c74fc80f8db8038f6a33648ffef5ac00a07ad402";
          hash = "sha256-OzVvy/L6jfEgGx3dMdhe/PkfMAWVV0HQ9wGy500++fw=";
        };

        sc = pkgs.supercollider-with-sc3-plugins;

        # Las clases de sclang: SuperDirt, Vowel y las de sc3-plugins (MdaPiano…). El envoltorio de
        # supercollider-with-sc3-plugins solo da los UGens de scsynth; sin las clases, SuperDirt no carga superpiano,
        # supersaw, superchip…
        sclangConf = pkgs.writeText "sclang_conf.yaml" ''
          includePaths:
            - ${superdirt}
            - ${vowel}
            - ${pkgs.supercolliderPlugins.sc3-plugins}/share/SuperCollider/Extensions
          excludePaths: []
          postInlineWarnings: false
        '';
        arranque = pkgs.replaceVars ./estudio/superdirt.scd {
          plugins = "${sc}/lib/SuperCollider/plugins";
          inherit dirtSamples;
        };

        ghcTidal = pkgs.haskellPackages.ghcWithPackages (p: [ p.tidal ]);
        # El BootTidal.hs oficial del paquete (su ruta lleva la plataforma dentro: se copia a un sitio fijo).
        bootTidal = pkgs.runCommand "BootTidal.hs" { } ''
          cp "$(find ${pkgs.haskellPackages.tidal.data} -name BootTidal.hs | head -1)" "$out"
        '';

        # El editor: Emacs con el aire de Doom, montado con Nix (Doom de verdad no se deja fijar). which-key viene
        # con Emacs.
        emacs = pkgs.emacs.pkgs.withPackages (e: [
          e.tidal
          e.doom-themes
          e.doom-modeline
          e.nerd-icons
          e.evil
          e.general
          e.rainbow-delimiters
          e.vertico
          e.orderless
          e.marginalia
        ]);
        # Las fuentes del editor (JetBrains Mono y los iconos de la modeline) junto a las del sistema, sin instalar
        # nada: un fonts.conf que incluye el del sistema (si lo hay) y añade estas.
        fuentes = pkgs.writeText "fonts.conf" ''
          <?xml version="1.0"?>
          <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
          <fontconfig>
            <include ignore_missing="yes">/etc/fonts/fonts.conf</include>
            <dir>${pkgs.jetbrains-mono}/share/fonts</dir>
            <dir>${pkgs.nerd-fonts.symbols-only}/share/fonts</dir>
            <cachedir prefix="xdg">fontconfig</cachedir>
          </fontconfig>
        '';

        # Un guion de estudio/ con su PATH y sus variables, lanzado con bash (nunca su shebang: en el sandbox no
        # hay /usr/bin/env).
        guion = nombre: fichero: entradas: variables: pkgs.writeShellScriptBin nombre ''
          export PATH=${lib.makeBinPath (entradas ++ [ pkgs.coreutils pkgs.git ])}:$PATH
          ${lib.concatStrings (lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg v}\n") variables)}
          exec ${pkgs.bash}/bin/bash ${fichero} "$@"
        '';

        superdirtArranque = guion "superdirt-arranque" ./estudio/superdirt.sh [ sc pkgs.pipewire.jack ] {
          ESTUDIO_SCLANG_CONF = sclangConf;
          ESTUDIO_ARRANQUE = arranque;
        };
        comprobar = guion "comprobar" ./estudio/comprobar.sh [ pkgs.gawk pkgs.findutils pkgs.gnused ] {
          ESTUDIO_GHCI = "${ghcTidal}/bin/ghci";
          ESTUDIO_SILENCIO = ./estudio/silencio.ghci;
          ESTUDIO_TROCEAR = ./estudio/trocear.awk;
        };
        prueba = guion "prueba" ./estudio/test.sh [ superdirtArranque pkgs.jack2 pkgs.gnugrep pkgs.util-linux ] {
          ESTUDIO_LIBJACK = "${pkgs.jack2}/lib";
        };
        tocar = guion "tocar" ./estudio/tocar.sh [ pkgs.gawk ] { ESTUDIO_TROCEAR = ./estudio/trocear.awk; };
        grabar = guion "grabar" ./estudio/rec.sh [ pkgs.pipewire pkgs.pulseaudio ] { };
        piano = guion "piano" ./estudio/piano.sh [ pkgs.fluidsynth pkgs.vmpk pkgs.alsa-utils ] {
          ESTUDIO_SOUNDFONT = "${pkgs.soundfont-ydp-grand}/share/soundfonts/YDP-GrandPiano.sf2";
        };

        # El panel de nix run .#dev: SuperDirt y un Tidal que lee de .data/tidal.in (lo que manda nix run .#tocar).
        panel = pkgs.writeText "estudio.yaml" (builtins.toJSON {
          version = "0.5";
          shell = { shell_command = "${pkgs.bash}/bin/bash"; shell_argument = "-c"; };
          processes = {
            superdirt = {
              command = "${superdirtArranque}/bin/superdirt-arranque";
              availability.restart = "on_failure";
            };
            tidal = {
              command = "touch .data/tidal.in && ${pkgs.coreutils}/bin/tail -n0 -F .data/tidal.in"
                + " | ${ghcTidal}/bin/ghci -ignore-dot-ghci -ghci-script ${bootTidal}";
              depends_on.superdirt.condition = "process_started";
              availability.restart = "on_failure";
            };
          };
        });

        editor = pkgs.writeShellScriptBin "editor" ''
          export PATH=${lib.makeBinPath [ ghcTidal pkgs.git ]}:$PATH
          export ESTUDIO_GHCI=${ghcTidal}/bin/ghci ESTUDIO_BOOT=${bootTidal} FONTCONFIG_FILE=${fuentes}
          cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" || exit 2
          # El init.el del árbol de trabajo (se cambia sin reconstruir); si no está, el del flake.
          init=estudio/init.el
          [ -f "$init" ] || init=${./estudio/init.el}
          if [ "''${1:-}" = --comprobar ]; then
            exec ${emacs}/bin/emacs --batch -l "$init" -f estudio-comprobar
          fi
          exec ${emacs}/bin/emacs -q -l "$init" "$@"
        '';
      };

      # Una app que corre en la raíz del proyecto (donde están .data/, samples/ y las canciones).
      enLaRaiz = pkgs: nombre: texto: {
        type = "app";
        program = "${pkgs.writeShellScript nombre ''
          set -uo pipefail
          cd "$(${pkgs.git}/bin/git rev-parse --show-toplevel 2>/dev/null || pwd)" || exit 2
          ${texto}
        ''}";
      };
    in
    {
      apps = paraCada (pkgs:
        let e = estudio pkgs; in {
          dev = enLaRaiz pkgs "dev" ''
            mkdir -p .data
            echo "dev: el estudio en un panel: superdirt (SuperDirt, puerto ''${ESTUDIO_PUERTO:-57120}) y tidal (lee .data/tidal.in: nix run .#tocar)" >&2
            echo "dev: el registro del panel, en .data/process-compose.log; salir con Ctrl+C" >&2
            exec ${pkgs.process-compose}/bin/process-compose up -f ${e.panel} \
              -U -u .data/process-compose.sock -L .data/process-compose.log "$@"
          '';
          tocar = { type = "app"; program = "${e.tocar}/bin/tocar"; };
          "rec" = { type = "app"; program = "${e.grabar}/bin/grabar"; };
          check = enLaRaiz pkgs "check" ''exec ${e.comprobar}/bin/comprobar "$@"'';
          test = enLaRaiz pkgs "test" ''exec ${e.prueba}/bin/prueba "$@"'';
          editor = { type = "app"; program = "${e.editor}/bin/editor"; };
        });

      packages = paraCada (pkgs:
        let e = estudio pkgs; in {
          inherit (e) superdirtArranque comprobar editor piano;
          default = e.superdirtArranque;
        });

      checks = paraCada (pkgs:
        let e = estudio pkgs; in {
          # Las canciones son los tests del proyecto: cada .tidal evalúa, sin sonar (en el sandbox no hay audio).
          canciones = pkgs.runCommand "canciones" { } ''
            export HOME=$TMPDIR
            cd ${self}
            ${e.comprobar}/bin/comprobar
            touch $out
          '';
          # El estudio entero se construye (SuperDirt, Dirt-Samples, sc3-plugins, el editor y las herramientas).
          estudio = pkgs.symlinkJoin {
            name = "estudio";
            paths = [ e.superdirtArranque e.prueba e.tocar e.grabar e.editor e.piano ];
          };
        });

      devShells = paraCada (pkgs:
        let e = estudio pkgs; in {
          default = pkgs.mkShell {
            packages = [
              e.sc
              e.ghcTidal
              e.superdirtArranque
              e.piano
              pkgs.process-compose
              pkgs.audacity # editor de muestras
              pkgs.vmpk # teclado en pantalla (orden piano)
              pkgs.fluidsynth
              pkgs.mixxx # mezclar los WAV
              pkgs.ffmpeg # medir y masterizar
              pkgs.pipewire.jack
            ];
          };
        });
    };
}

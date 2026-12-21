{
  # Un estudio de música en código: SuperCollider + SuperDirt + TidalCycles, todo fijado por Nix.
  #
  #   nix run .#dev                     el estudio a la vista: SuperDirt y Tidal en un panel de procesos
  #   nix run .#tocar -- X.tidal        manda una canción entera al Tidal del panel (--parar: silencio)
  #   nix run .#rec -- X.wav            graba lo que suena (Ctrl+C para parar)
  #   nix run .#check                   cada canción .tidal evalúa en ghci, sin sonar (los tests de las canciones)
  #   nix run .#test                    el estudio arranca contra un JACK de mentira, sin sonar
  #   nix run .#editor [-- X.tidal]     el editor: Spacemacs fijado, con la config del proyecto (estudio/spacemacs.d),
  #                                     tidal-mode y los .el de herramientas/ (F5 toca, F6 el bloque, F8 para, F1 ayuda)
  #   nix run .#editor-simple           el de repuesto: un Emacs con el aire de Doom (estudio/init.el)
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
        # El BootTidal.hs oficial del paquete (su ruta lleva la plataforma dentro: se copia a un sitio fijo), con el
        # Tidal del estudio (estudio/boot-tidal.ghci: los puertos del plato y Link) en lugar de su «mkTidal».
        bootTidal = pkgs.runCommand "BootTidal.hs" { } ''
          oficial="$(find ${pkgs.haskellPackages.tidal.data} -name BootTidal.hs | head -1)"
          grep -qx "tidalInst <- mkTidal" "$oficial" || { echo "BootTidal.hs ya no crea el Tidal con mkTidal"; exit 1; }
          awk -v f=${./estudio/boot-tidal.ghci} '$0 == "tidalInst <- mkTidal" { while ((getline l < f) > 0) print l; next } { print }' \
            "$oficial" > "$out"
        '';

        # El editor sencillo (editor-simple, el de repuesto): Emacs con el aire de Doom, montado con Nix. which-key
        # viene con Emacs.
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
        # El editor: Spacemacs de verdad, fijado por rev y hash. Su configuración es del proyecto
        # (estudio/spacemacs.d/); los paquetes de sus capas los da Nix (abajo), para que no baje nada de ELPA.
        spacemacs = pkgs.fetchFromGitHub {
          owner = "syl20bnr";
          repo = "spacemacs";
          rev = "c2b804e0b6fb4d0d4ddea97f334239cbc79edeab"; # develop, 19-dic-2026
          hash = "sha256-oA1BVcFl1oYH0qL45zCTBg089eaaV4cogPrbp3AUuwA=";
        };
        emacsSpacemacs = pkgs.emacs.pkgs.withPackages (e: map (n: e.${n}) paquetesSpacemacs ++ paquetesFuera e);
        # Los paquetes que usan las capas de estudio/spacemacs.d (la distribución «spacemacs» y la capa estudio), de
        # nixpkgs. Si se añade una capa y falta alguno, «nix run .#editor -- --comprobar» dice qué ha bajado de ELPA:
        # va aquí (o abajo, si nixpkgs no lo tiene).
        paquetesSpacemacs = [
          "ace-link" "ace-window" "aggressive-indent" "all-the-icons" "anzu" "async" "auto-highlight-symbol" "avy"
          "bind-map" "centered-cursor-mode" "cfrs" "clean-aindent-mode" "column-enforce-mode" "cond-let" "dash"
          "define-word" "devdocs" "diminish" "dired-quick-sort" "disable-mouse" "dotenv-mode" "drag-stuff"
          "dumb-jump" "eval-sexp-fu" "evil" "evil-anzu" "evil-args" "evil-cleverparens" "evil-collection"
          "evil-easymotion" "evil-exchange" "evil-goggles" "evil-indent-plus" "evil-lion" "evil-lisp-state"
          "evil-matchit" "evil-nerd-commenter" "evil-numbers" "evil-surround" "evil-textobj-line" "evil-tutor"
          "evil-visual-mark-mode" "evil-visualstar" "expand-region" "eyebrowse" "f" "fancy-battery" "golden-ratio"
          "google-translate" "goto-chg" "helm" "helm-comint" "helm-core" "helm-descbinds" "helm-make"
          "helm-mode-manager" "helm-org" "helm-projectile" "helm-purpose" "helm-xref" "highlight-indentation"
          "highlight-numbers" "highlight-parentheses" "hl-todo" "ht" "hungry-delete" "hydra" "iedit" "imenu-list"
          "indent-guide" "link-hint" "lorem-ipsum" "lv" "multi-line" "nerd-icons" "open-junk-file" "org-superstar"
          "page-break-lines" "paradox" "paredit" "parent-mode" "password-generator" "pcre2el" "persp-mode" "pfuture"
          "popup" "popwin" "posframe" "powerline" "projectile" "quickrun" "rainbow-delimiters" "restart-emacs" "s"
          "shift-number" "shut-up" "smartparens" "spaceline" "spinner" "string-edit-at-point" "string-inflection"
          "symbol-overlay" "symon" "tidal" "toc-org" "treemacs" "treemacs-evil" "treemacs-icons-dired"
          "treemacs-persp" "treemacs-projectile" "undo-fu-session" "uuidgen" "visual-fill-column" "vi-tilde-fringe"
          "volatile-highlights" "vundo" "wfnames" "wgrep" "window-purpose" "winum" "writeroom-mode" "ws-butler"
        ];
        # Lo que nixpkgs no tiene. Spacemacs lo bajaría con quelpa: de GitHub (por su receta, a veces de un fork) o de
        # su propio código (los paquetes «locales» de sus capas, que quelpa ni siquiera puede copiar del store). Aquí,
        # construidos con melpaBuild: los de GitHub, fijados por rev y hash (los mismos que baja Spacemacs).
        paquetesFuera = e:
          let
            paquete = pname: src: deps: e.melpaBuild {
              inherit pname src;
              version = "20261219";
              packageRequires = map (d: e.${d}) deps;
              ignoreCompilationError = true;
            };
            deGithub = pname: owner: repo: rev: hash: deps:
              paquete pname (pkgs.fetchFromGitHub { inherit owner repo rev hash; }) deps;
            local = pname: capa: deps: paquete pname "${spacemacs}/layers/${capa}/local/${pname}" deps;
          in
          [
            (deGithub "avy-jump-helm-line" "sunlin7" "avy-jump-helm-line" "93a8c0039743a6fcf1f6a4eabe9736ed658b8da1"
              "sha256-V+TZtG9oNhY3trjcrXv6l8eDR7UEQweK6onc1pV0jbQ=" [ "avy" "helm" ])
            (deGithub "helm-ag" "smile13241324" "helm-ag" "8d61b22ad5b0fdc2715779bae0312305499bb643"
              "sha256-KdJhnlmfhpFs+Ww4/COwtGGkSyNWvo0xux4d/83suxw=" [ "helm" ])
            (deGithub "hide-comnt" "emacsmirror" "hide-comnt" "d1e94f5152f20b2dc7b0d42898c1db37e5be57a6"
              "sha256-NGEYHuG83oqdi4fHzeL4/cgNV6jRCp7tdHJgfZJLUQA=" [ ])
            (deGithub "term-cursor" "h0d" "term-cursor.el" "d6c9b46c6ad73875db4ce04cac335846f86fb7e7"
              "sha256-pob9XWj1QSDyDGM7EuY75oHBPv1MRYZCa7WTfyRBAko=" [ ])
            (deGithub "info+" "emacsmirror" "info-plus" "2ed7ba6df1a304ac2bffafcbcccf7cd646f69926"
              "sha256-JSdce8iHgenlVNQ2EHqNi5GN5cg05djpUeeP53B8ljE=" [ ])
            (deGithub "evil-escape" "smile13241324" "evil-escape" "ae3ead684c8334836a0c8c4bdd2f53f7c1403bf4"
              "sha256-JUf70iwcyfcJygT4TF15HcZNhGfzj/QbJ9Rii5uPhUg=" [ "evil" ])
            (deGithub "evil-iedit-state" "smile13241324" "evil-iedit-state" "a44bc05acb49708aba124129d0e941084e8e14b6"
              "sha256-AuwsoJvD/F7/Cg6ufaq7wJa95s8Qj0HKvreDQhVEv/4=" [ "evil" "iedit" ])
            (local "evil-evilified-state" "+distributions/spacemacs-bootstrap" [ "evil" "bind-map" ])
            (local "holy-mode" "+distributions/spacemacs-bootstrap" [ "evil" ])
            (local "hybrid-mode" "+distributions/spacemacs-bootstrap" [ "evil" ])
            (local "evil-unimpaired" "+spacemacs/spacemacs-evil" [ "dash" "f" "evil" ])
            (local "space-doc" "+spacemacs/spacemacs-org" [ ])
            (local "spacemacs-purpose-popwin" "+spacemacs/spacemacs-purpose" [ "window-purpose" "popwin" ])
            (local "spacemacs-whitespace-cleanup" "+spacemacs/spacemacs-editing" [ "ws-butler" ])
          ];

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
        # hay /usr/bin/env). Antes, el plato (estudio/plato.sh): sus puertos, su carpeta de datos y sus nombres de JACK.
        guion = nombre: fichero: entradas: variables: pkgs.writeShellScriptBin nombre ''
          export PATH=${lib.makeBinPath (entradas ++ [ pkgs.coreutils pkgs.git ])}:$PATH
          ${lib.concatStrings (lib.mapAttrsToList (k: v: "export ${k}=${lib.escapeShellArg v}\n") variables)}
          source ${./estudio/plato.sh}
          exec ${pkgs.bash}/bin/bash ${fichero} "$@"
        '';

        superdirtArranque = guion "superdirt-arranque" ./estudio/superdirt.sh
          [ sc pkgs.pipewire.jack pkgs.jack-example-tools pkgs.pulseaudio pkgs.jq pkgs.gawk pkgs.gnugrep pkgs.coreutils ] {
          ESTUDIO_SCLANG_CONF = sclangConf;
          ESTUDIO_ARRANQUE = arranque;
          ESTUDIO_INSTRUMENTOS = ./estudio/instrumentos;
        };

        # El rack: Carla sin ventana, por JACK, con las capas de Surge XT y la mezcla (LSP y Dragonfly), en LV2.
        # Dragonfly sale como roto en ARM en nixpkgs, pero compila y suena en aarch64-linux.
        dragonfly = pkgs.dragonfly-reverb.overrideAttrs (o: { meta = o.meta // { badPlatforms = [ ]; }; });
        plugins = [ pkgs.surge-xt pkgs.lsp-plugins dragonfly ];
        rack = guion "rack" ./estudio/rack.sh
          [ pkgs.carla pkgs.pipewire.jack pkgs.jack-example-tools pkgs.liblo pkgs.pulseaudio pkgs.jq pkgs.gawk pkgs.lilv
            pkgs.gnugrep pkgs.gnused pkgs.findutils pkgs.fluidsynth pkgs.alsa-utils pkgs.pipewire ]
          {
            ESTUDIO_SURGE_PATCHES = "${pkgs.surge-xt}/share/surge-xt/patches_factory";
            # --probar: un Surge XT aparte (surge-xt-cli, solo ALSA) por el ALSA de PipeWire.
            ESTUDIO_SURGE_CLI = "${pkgs.surge-xt}/bin/surge-xt-cli";
            ESTUDIO_ALSA_PIPEWIRE = "${pkgs.pipewire}/lib/alsa-lib";
            # El banco General MIDI de las capas «gm» (FluidR3_GM, MIT).
            ESTUDIO_SOUNDFONT_GM = "${pkgs.soundfont-fluid}/share/soundfonts/FluidR3_GM2-2.sf2";
            ESTUDIO_RACK = ./estudio/rack;
            ESTUDIO_INSTRUMENTOS = ./estudio/instrumentos;
            LV2_PATH = lib.concatMapStringsSep ":" (p: "${p}/lib/lv2") plugins;
          };
        comprobar = guion "comprobar" ./estudio/comprobar.sh [ pkgs.gawk pkgs.findutils pkgs.gnused ] {
          ESTUDIO_GHCI = "${ghcTidal}/bin/ghci";
          ESTUDIO_SILENCIO = ./estudio/silencio.ghci;
          ESTUDIO_TROCEAR = ./estudio/trocear.awk;
          ESTUDIO_CABECERA = ./estudio/cabecera.awk;
        };
        prueba = guion "prueba" ./estudio/test.sh
          [ superdirtArranque rack grabar grabarCancion compas pkgs.jack2 pkgs.a2jmidid pkgs.jack-example-tools pkgs.liblo
            pkgs.sox pkgs.gawk pkgs.gnugrep pkgs.util-linux
            red mesa tocar pkgs.pipewire pkgs.wireplumber pkgs.alsa-utils ]
          {
            ESTUDIO_LIBJACK = "${pkgs.jack2}/lib";
            # Tidal, para la prueba de Link (dos Tidal que comparten el tempo).
            ESTUDIO_GHCI = "${ghcTidal}/bin/ghci";
            ESTUDIO_BOOT = "${bootTidal}";
            # Dos PipeWire de mentira para la prueba de .#enviar y .#recibir.
            ESTUDIO_RED_PRUEBA_CONF = ./estudio/red-prueba.conf;
            ESTUDIO_INSTRUMENTOS = ./estudio/instrumentos;
          };
        tocar = guion "tocar" ./estudio/tocar.sh [ pkgs.gawk ] {
          ESTUDIO_TROCEAR = ./estudio/trocear.awk;
          # --una-vez: el final de la canción, de la cabecera y del compás que suena.
          ESTUDIO_COMPAS_BIN = "${compas}/bin/compas";
          ESTUDIO_CABECERA = ./estudio/cabecera.awk;
        };
        # El compás que suena (lo escribe SuperDirt) con la cabecera de la canción: el pane del compás y .#grabar.
        compas = guion "compas" ./estudio/compas.sh [ pkgs.gawk ] { ESTUDIO_CABECERA = ./estudio/cabecera.awk; };
        # .#grabar: la canción de punta a punta (rec, tocar, parar tras el último compás, recortar, masterizar, ogg).
        grabarCancion = guion "grabar-cancion" ./estudio/grabar.sh
          [ pkgs.gawk pkgs.sox pkgs.ffmpeg-headless pkgs.jq pkgs.util-linux ]
          {
            ESTUDIO_REC = "${grabar}/bin/grabar";
            ESTUDIO_TOCAR = "${tocar}/bin/tocar";
            ESTUDIO_COMPAS_BIN = "${compas}/bin/compas";
            ESTUDIO_CABECERA = ./estudio/cabecera.awk;
          };
        # El directo (nix run .#directo): OBS del flake (NVENC, si la máquina lo tiene) con su configuración en .data,
        # una pantalla X propia (Xvfb) con el editor, projectM y cava, y el audio solo del limitador.
        directo = guion "directo" ./estudio/directo.sh
          [ pkgs.xvfb pkgs.xterm pkgs.xdotool pkgs.projectm-sdl-cpp pkgs.cava pkgs.pipewire pkgs.pulseaudio pkgs.jq
            pkgs.gawk pkgs.gnused pkgs.gnugrep pkgs.findutils pkgs.util-linux pkgs.diffutils ]
          {
            ESTUDIO_OBS = "${pkgs.obs-studio}/bin/obs";
            ESTUDIO_OBS_PLUGINS = "${pkgs.obs-studio}/lib/obs-plugins";
            ESTUDIO_OBS_VERSION = pkgs.obs-studio.version;
            # Los presets de projectM (los de projectm_3, LGPL; projectMSDL no trae ninguno: sin ellos, solo el logo).
            ESTUDIO_PROJECTM_PRESETS = "${pkgs.projectm_3}/share/projectM/presets";
            ESTUDIO_ESCENAS = ./estudio/directo/escenas.json;
            ESTUDIO_EDITOR = "${editor}/bin/editor";
            ESTUDIO_CAVA_CONF = ./estudio/cava.conf;
            # El subtítulo del directo: la cabecera del último cambio de un jam.
            ESTUDIO_SUBTITULO_AWK = ./estudio/subtitulo.awk;
            FONTCONFIG_FILE = fuentes;
          };
        grabar = guion "grabar" ./estudio/rec.sh [ pkgs.pipewire pkgs.pipewire.jack pkgs.jack-example-tools pkgs.gnugrep pkgs.gawk pkgs.sox pkgs.coreutils ] {
          # ESTUDIO_REC_PISTAS (.#grabar --pistas): las capas de Surge XT, de «instrumentos».
          ESTUDIO_INSTRUMENTOS = ./estudio/instrumentos;
        };
        # .#teclado [CAPA]: un teclado MIDI enchufado solo a una capa de Surge XT.
        teclado = guion "teclado" ./estudio/teclado.sh [ pkgs.pipewire pkgs.jack-example-tools pkgs.gnugrep pkgs.gawk ] {
          ESTUDIO_INSTRUMENTOS = ./estudio/instrumentos;
        };
        # La documentación (docs/): los diagramas, de su fuente en Graphviz (docs/diagramas/*.dot) a SVG, y
        # docs/estudio.org a HTML con un Emacs en batch (-Q: sin la configuración de nadie). Un enlace roto la para.
        docsHtml = pkgs.runCommand "estudio-docs" { nativeBuildInputs = [ pkgs.graphviz pkgs.emacs-nox ]; } ''
          export HOME=$TMPDIR FONTCONFIG_FILE=${pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; }}
          cp -r ${./docs} docs && chmod -R u+w docs && cd docs
          for d in diagramas/*.dot; do dot -Tsvg "$d" -o "''${d%.dot}.svg"; done
          emacs -Q --batch -l ${./estudio/docs-exportar.el}
          mkdir -p $out/diagramas
          cp index.html $out/ && cp diagramas/*.svg $out/diagramas/
        '';
        # .#docs: la documentación en el navegador (o servida en local con --servir).
        docs = guion "docs" ./estudio/docs.sh [ pkgs.xdg-utils pkgs.darkhttpd ] { ESTUDIO_DOCS_HTML = docsHtml; };
        # .#strudel-url FICHERO.js: el enlace de Strudel con el código dentro (base64 y encodeURIComponent).
        strudelUrl = guion "strudel-url" ./estudio/strudel-url.sh [ pkgs.coreutils pkgs.gnused ] { };
        # .#nueva NOMBRE: una canción desde la plantilla (cabecera, setcps, seccion, programas y bends, resetCycles).
        nueva = guion "nueva" ./estudio/nueva.sh [ pkgs.gawk ] {
          ESTUDIO_PLANTILLA = ./estudio/nueva.plantilla;
          ESTUDIO_INSTRUMENTOS = ./estudio/instrumentos;
        };
        # .#mesa: el crossfader de los dos platos (el de aquí y el que llega por la red), con teclado o un mando MIDI.
        mesa = guion "mesa" ./estudio/mesa.sh [ pkgs.pipewire pkgs.jq pkgs.gawk pkgs.gnugrep pkgs.alsa-utils ] { };
        # .#enviar y .#recibir: el audio del estudio de un portátil a otro por la red privada (ROC, de PipeWire).
        red = guion "red" ./estudio/red.sh [ pkgs.pipewire pkgs.gawk pkgs.gnugrep pkgs.iproute2 ] {
          ESTUDIO_PIPEWIRE = "${pkgs.pipewire}/bin/pipewire";
        };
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
              # ESTUDIO_CAPAS: el estado de las capas para el panel del directo (lo escribe boot-tidal.ghci cada segundo).
              command = "export ESTUDIO_CAPAS=\"$ESTUDIO_DATA/capas\"; touch \"$ESTUDIO_DATA/tidal.in\" && ${pkgs.coreutils}/bin/tail -n0 -F \"$ESTUDIO_DATA/tidal.in\""
                + " | ${ghcTidal}/bin/ghci -ignore-dot-ghci -ghci-script ${bootTidal}";
              depends_on.superdirt.condition = "process_started";
              availability.restart = "on_failure";
            };
            carla = {
              command = "${rack}/bin/rack carla";
              availability.restart = "on_failure";
            };
            gm = {
              command = "${rack}/bin/rack gm";
              availability.restart = "on_failure";
            };
            cables = {
              command = "${rack}/bin/rack cables";
              depends_on.superdirt.condition = "process_started";
              depends_on.carla.condition = "process_started";
              availability.restart = "on_failure";
            };
          };
        });

        # nix run .#dev: el panel del estudio, en la raíz del proyecto. Con ESTUDIO_PLATO=b, el segundo estudio (sus
        # puertos, su carpeta y sus nombres de JACK: estudio/plato.sh), al lado del primero sin pisarlo.
        estudioDev = pkgs.writeShellScriptBin "dev" ''
          export PATH=${lib.makeBinPath [ pkgs.git pkgs.coreutils ]}:$PATH
          source ${./estudio/plato.sh}
          mkdir -p "$ESTUDIO_DATA"
          d=''${ESTUDIO_DATA#"$PWD"/}
          echo "dev: el estudio en un panel (plato $ESTUDIO_PLATO, datos en $d): superdirt (SuperDirt, puerto $ESTUDIO_PUERTO;" >&2
          echo "dev: scsynth en $ESTUDIO_PUERTO_SCSYNTH), tidal (lee $d/tidal.in: nix run .#tocar; controles en $ESTUDIO_PUERTO_TIDAL)," >&2
          echo "dev: carla (el rack: Surge XT, compresores, sala, EQ y limitador; verlo: nix run .#rack), gm (FluidSynth: las capas" >&2
          echo "dev: General MIDI de instrumentos, como las guitarras) y cables (JACK)" >&2
          echo "dev: el registro del panel, en $d/process-compose.log; salir con Ctrl+C" >&2
          exec ${pkgs.process-compose}/bin/process-compose up -f ${panel} \
            -U -u "$ESTUDIO_DATA/process-compose.sock" -L "$ESTUDIO_DATA/process-compose.log" "$@"
        '';

        # Las herramientas del estudio. De terminal: también en el PATH de los panes de nix run .#ide. Gráficas:
        # también en nix develop; ide abre algunas (cables, medidor, visualizador, muestras y Carla).
        herramientasTerminal = [
          pkgs.zellij pkgs.fish pkgs.cava pkgs.process-compose pkgs.pulsemixer pkgs.pipewire pkgs.pipewire.jack
          pkgs.pulseaudio pkgs.sox pkgs.coreutils pkgs.util-linux pkgs.gnused pkgs.gnugrep pkgs.gawk
        ];
        herramientasGraficas = [
          pkgs.qpwgraph pkgs.ebumeter pkgs.sonic-visualiser pkgs.projectm-sdl-cpp pkgs.audacity pkgs.samplv1
          pkgs.drumkv1 pkgs.hydrogen pkgs.carla
        ];
        ide = pkgs.writeShellScriptBin "ide" ''
          export ESTUDIO_IDE_PATH=${lib.makeBinPath (herramientasTerminal ++ herramientasGraficas ++ [ pkgs.wmctrl pkgs.iproute2 ])}
          export ESTUDIO_IDE_BIN="$0" ESTUDIO_EDITOR=${editor}/bin/editor ESTUDIO_DEV=${estudioDev}/bin/dev
          export ESTUDIO_RACK_BIN=${rack}/bin/rack ESTUDIO_IDE_KDL=${./estudio/ide.kdl}
          export ESTUDIO_COMPAS_BIN=${compas}/bin/compas
          export ESTUDIO_ZELLIJ_CONF=${./estudio/zellij.kdl} ESTUDIO_CAVA_CONF=${./estudio/cava.conf}
          source ${./estudio/plato.sh}
          exec ${pkgs.bash}/bin/bash ${./estudio/ide.sh} "$@"
        '';

        editorSimple = pkgs.writeShellScriptBin "editor-simple" ''
          export PATH=${lib.makeBinPath [ ghcTidal pkgs.git ]}:$PATH
          export ESTUDIO_GHCI=${ghcTidal}/bin/ghci ESTUDIO_BOOT=${bootTidal} FONTCONFIG_FILE=${fuentes}
          cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" || exit 2
          source ${./estudio/plato.sh}
          # El init.el del árbol de trabajo (se cambia sin reconstruir); si no está, el del flake.
          init=estudio/init.el
          [ -f "$init" ] || init=${./estudio/init.el}
          if [ "''${1:-}" = --comprobar ]; then
            exec ${emacs}/bin/emacs --batch -l "$init" -f estudio-comprobar
          fi
          exec ${emacs}/bin/emacs -q -l "$init" "$@"
        '';

        # Spacemacs: su código, del store (de solo lectura); lo que escribe (la caché, el elpa, que se queda vacío),
        # en .data/spacemacs/ del proyecto (ESTUDIO_DATOS), con user-emacs-directory ahí: nunca en el HOME. La
        # configuración, la de estudio/spacemacs.d del árbol de trabajo (SPACEMACSDIR) o, si no está, la del flake.
        editor = pkgs.writeShellScriptBin "editor" ''
          export PATH=${lib.makeBinPath [ ghcTidal pkgs.git pkgs.ripgrep pkgs.coreutils ]}:$PATH
          export ESTUDIO_GHCI=${ghcTidal}/bin/ghci ESTUDIO_BOOT=${bootTidal} FONTCONFIG_FILE=${fuentes}
          cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" || exit 2
          source ${./estudio/plato.sh}
          dir=estudio
          [ -f "$dir/spacemacs.d/init.el" ] || dir=${./estudio}
          SPACEMACSDIR="$(cd "$dir/spacemacs.d" && pwd)/"
          export SPACEMACSDIR
          datos="''${ESTUDIO_DATOS:-$ESTUDIO_DATA/spacemacs}"
          mkdir -p "$datos/emacs.d" || exit 2
          datos="$(cd "$datos" && pwd)"
          # Dos cargadores: Spacemacs se carga del store, con user-emacs-directory en .data.
          for f in early-init init; do
            printf ';; -*- lexical-binding: t -*-\n(setq user-emacs-directory "%s/emacs.d/")\n(load "%s/%s.el" nil t)\n' \
              "$datos" "${spacemacs}" "$f" > "$datos/emacs.d/$f.el"
          done
          # Mientras arranca, la línea de mensajes callada (todo sigue en *Messages*): Spacemacs dice «Loading
          # /ruta/del/proyecto/...» y en un directo se vería la ruta (con el usuario). Al acabar, se limpia y vuelve.
          printf '(setq inhibit-message t)\n(add-hook (quote window-setup-hook) (lambda () (setq inhibit-message nil) (message "")) 90)\n' \
            >> "$datos/emacs.d/early-init.el"
          # Las notas de la versión de Spacemacs, ya vistas: la portada es la del estudio.
          mkdir -p "$datos/emacs.d/.cache"
          [ -f "$datos/emacs.d/.cache/spacemacs-buffer.el" ] ||
            printf ';; -*- lexical-binding: t -*-\n(setq spacemacs-buffer--release-note-version "9999")\n' \
              > "$datos/emacs.d/.cache/spacemacs-buffer.el"
          if [ "''${1:-}" = --comprobar ]; then
            exec ${emacsSpacemacs}/bin/emacs --batch -l "$datos/emacs.d/early-init.el" -l "$datos/emacs.d/init.el" \
              -f estudio-spacemacs-comprobar
          fi
          # -q y los cargadores a mano, no --init-directory: con él, Emacs aún lee el ~/.emacs de quien lo abre (y
          # entonces ni siquiera carga el nuestro).
          exec ${emacsSpacemacs}/bin/emacs -q -l "$datos/emacs.d/early-init.el" -l "$datos/emacs.d/init.el" "$@"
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
          dev = enLaRaiz pkgs "dev" ''exec ${e.estudioDev}/bin/dev "$@"'';
          # El estudio entero: zellij con el layout (agente, editor, panel y cava) y las apps gráficas; --terminal,
          # solo zellij; --comprobar, sin abrir nada.
          ide = enLaRaiz pkgs "ide" ''exec ${e.ide}/bin/ide "$@"'';
          herramientas = enLaRaiz pkgs "herramientas" ''exec ${e.ide}/bin/ide herramientas "$@"'';
          tocar = { type = "app"; program = "${e.tocar}/bin/tocar"; };
          "rec" = { type = "app"; program = "${e.grabar}/bin/grabar"; };
          # La canción de punta a punta en un ogg masterizado (-14 LUFS, -1 dBTP).
          grabar = { type = "app"; program = "${e.grabarCancion}/bin/grabar-cancion"; };
          directo = enLaRaiz pkgs "directo" ''exec ${e.directo}/bin/directo "$@"'';
          # El audio del estudio a otro portátil, y el del otro aquí, por la red privada.
          enviar = enLaRaiz pkgs "enviar" ''exec ${e.red}/bin/red enviar "$@"'';
          recibir = enLaRaiz pkgs "recibir" ''exec ${e.red}/bin/red recibir "$@"'';
          # La mesa: el volumen del plato A (el de aquí) y del B (el de .#recibir), con un crossfader.
          mesa = enLaRaiz pkgs "mesa" ''exec ${e.mesa}/bin/mesa "$@"'';
          # Una canción nueva desde la plantilla, en tidal/.
          nueva = enLaRaiz pkgs "nueva" ''exec ${e.nueva}/bin/nueva "$@"'';
          # El enlace de Strudel de un .js (el código, dentro del enlace).
          strudel-url = enLaRaiz pkgs "strudel-url" ''exec ${e.strudelUrl}/bin/strudel-url "$@"'';
          # Un teclado MIDI, solo a una capa (Ctrl+C lo suelta).
          teclado = enLaRaiz pkgs "teclado" ''exec ${e.teclado}/bin/teclado "$@"'';
          # Esta documentación, en HTML con sus diagramas (docs/).
          docs = enLaRaiz pkgs "docs" ''exec ${e.docs}/bin/docs "$@"'';
          check = enLaRaiz pkgs "check" ''exec ${e.comprobar}/bin/comprobar "$@"'';
          test = enLaRaiz pkgs "test" ''exec ${e.prueba}/bin/prueba "$@"'';
          editor = { type = "app"; program = "${e.editor}/bin/editor"; };
          editor-simple = { type = "app"; program = "${e.editorSimple}/bin/editor-simple"; };
          # La ventana de Carla con el rack que suena; con -- --comprobar, qué plugins, capas y patches tiene.
          rack = enLaRaiz pkgs "rack" ''
            if [ "''${1:-}" = --comprobar ]; then exec ${e.rack}/bin/rack comprobar; fi
            if [ "''${1:-}" = --probar ]; then shift; exec ${e.rack}/bin/rack probar "$@"; fi
            exec ${e.rack}/bin/rack ver
          '';
        });

      packages = paraCada (pkgs:
        let e = estudio pkgs; in {
          inherit (e) superdirtArranque comprobar editor editorSimple piano rack ide estudioDev docsHtml;
          default = e.superdirtArranque;
        });

      checks = paraCada (pkgs:
        let e = estudio pkgs; in {
          # .#check consulta los compases que dice la cabecera («-- N compases»), no 128 fijos: un error que solo sale
          # en el compás 150 lo pilla en una canción de 200 compases; y sin ese número en la cabecera, 128.
          check-compases = pkgs.runCommand "check-compases" { } ''
            export HOME=$TMPDIR
            capa='d1 $ whenmod 200 150 (const (s (error "tarde"))) $ s "bd"'
            printf '%s\n' '-- 200 compases: larga' "" "$capa" > larga.tidal
            printf '%s\n' '-- Sin el total' "" "$capa" > suelta.tidal
            if ${e.comprobar}/bin/comprobar larga.tidal > larga.log 2>&1; then
              cat larga.log; echo "check-compases: con «200 compases» no ve el error del compás 150"; exit 1
            fi
            grep -q 'tarde' larga.log || { cat larga.log; echo "check-compases: el fallo no es el del compás 150"; exit 1; }
            ${e.comprobar}/bin/comprobar suelta.tidal > suelta.log 2>&1 || { cat suelta.log; echo "check-compases: sin total no son 128"; exit 1; }
            grep -q '128 compases' suelta.log || { cat suelta.log; echo "check-compases: no dice cuántos compases mira"; exit 1; }
            echo "check-compases: mira los compases de la cabecera (200: ve el error del 150) y, sin total, 128"
            touch $out
          '';
          # El editor del layout abre solo la canción que suena: vigila .data/cancion (la escriben .#tocar, .#grabar y
          # F5), sin servidor ni socket. Emacs en batch con estudio.el, en un proyecto de mentira.
          editor-sigue = pkgs.runCommand "editor-sigue" { } ''
            export HOME=$TMPDIR
            mkdir -p proyecto/tidal proyecto/.data && cd proyecto
            echo 'd1 $ s "bd"' > tidal/a.tidal; echo 'd1 $ s "sn"' > tidal/b.tidal
            ESTUDIO_EL=${./estudio/estudio.el} ${e.emacs}/bin/emacs -Q --batch -l ${./estudio/editor-sigue.el} </dev/null 2>&1 |
              grep -v '^Loading\|lexical-binding\|elisp-enable\|Selecting Lisp\|for more information'
            [ "''${PIPESTATUS[0]}" -eq 0 ] || exit 1
            touch $out
          '';
          # .#ide no resucita una sesión muerta de zellij: resucitada, sus panes salen en pausa («Waiting to run») y
          # cada uno relanza el proceso que corría (el emacs ya sin su envoltorio: sin SPACEMACSDIR, el asistente de
          # primera vez). Con la lista de «zellij list-sessions -n» de mentira: viva, se engancha; muerta (EXITED), se
          # borra y se crea de nuevo; sin ella, se crea. Y la configuración del estudio no serializa sesiones.
          ide-sesion = pkgs.runCommand "ide-sesion" { } ''
            i=${e.ide}/bin/ide
            mal() { echo "ide-sesion: $*"; exit 1; }
            r=$(printf '%s\n' 'main [Created 2h ago] (current)' 'estudio-x [Created 3s ago] ' | $i sesion estudio-x)
            [ "$r" = engancha ] || mal "una sesión viva da «$r»"
            r=$(printf '%s\n' 'estudio-x [Created 1h ago] (EXITED - attach to resurrect)' | $i sesion estudio-x)
            [ "$r" = borra-y-crea ] || mal "una sesión muerta da «$r»"
            r=$(printf '%s\n' 'estudio-x-b [Created 1m ago] ' 'otra [Created 1m ago] ' | $i sesion estudio-x)
            [ "$r" = crea ] || mal "sin la sesión (solo estudio-x-b) da «$r»"
            r=$(: | $i sesion estudio-x)
            [ "$r" = crea ] || mal "sin ninguna sesión da «$r»"
            grep -qx 'session_serialization false' ${./estudio/zellij.kdl} || mal "estudio/zellij.kdl serializa las sesiones"
            echo "ide-sesion: viva, se engancha; muerta, se borra y se crea; sin ella, se crea; y no se serializa"
            touch $out
          '';
          # La documentación al día con el flake: cada app (de una sola fuente, attrNames de las apps) tiene su
          # entrada en la referencia y ninguna sobra; los enlaces internos y los diagramas existen; y el HTML sale.
          docs = pkgs.runCommand "docs" { } ''
            ${pkgs.bash}/bin/bash ${./estudio/docs-comprobar.sh} ${./docs} ${lib.escapeShellArgs (builtins.attrNames self.apps.${pkgs.stdenv.hostPlatform.system})}
            for f in index.html diagramas/mapa.svg diagramas/platos.svg diagramas/flujo.svg diagramas/jam.svg diagramas/platos-local.svg; do
              [ -s ${e.docsHtml}/$f ] || { echo "docs: el HTML no trae $f"; exit 1; }
            done
            ${pkgs.gnugrep}/bin/grep -q 'src="diagramas/mapa.svg"' ${e.docsHtml}/index.html || { echo "docs: el HTML no enseña el mapa"; exit 1; }
            touch $out
          '';
          # La plantilla de .#nueva pasa .#check tal cual, con la cabecera que leen el compás y .#grabar.
          nueva = pkgs.runCommand "nueva" { } ''
            export HOME=$TMPDIR
            mkdir proyecto && cd proyecto
            ${e.nueva}/bin/nueva de-prueba
            ${e.comprobar}/bin/comprobar tidal/de-prueba.tidal
            cabecera=$(${pkgs.gawk}/bin/awk -f ${./estudio/cabecera.awk} tidal/de-prueba.tidal | tr '\n' ' ')
            [ "$cabecera" = "total 32 bpm 120 seccion 0 7 INTRO seccion 8 15 ESTROFA seccion 16 23 ESTRIBILLO seccion 24 31 FINAL " ] ||
              { echo "nueva: la cabecera dice «$cabecera»"; exit 1; }
            for m in resetCycles 'setcps (120/60/4)' 'midibend 8192' 'progNum 3' 'let seccion'; do
              grep -qF "$m" tidal/de-prueba.tidal || { echo "nueva: a la plantilla le falta «$m»"; exit 1; }
            done
            if ${e.nueva}/bin/nueva de-prueba 2>/dev/null; then echo "nueva: pisa una canción que ya existe"; exit 1; fi
            echo "nueva: la plantilla pasa check, con su cabecera, y no pisa"
            touch $out
          '';
          # .#strudel-url: el enlace de un código conocido es el que da Strudel, y uno largo y con tildes vuelve
          # entero al deshacerlo (sin cortes de línea en el base64).
          strudel-url = pkgs.runCommand "strudel-url" { nativeBuildInputs = [ pkgs.coreutils pkgs.gnused ]; } ''
            printf 's("bd sd")' > corta.js
            url=$(${e.strudelUrl}/bin/strudel-url corta.js)
            [ "$url" = "https://strudel.cc/#cygiYmQgc2QiKQ%3D%3D" ] || { echo "strudel-url: da «$url»"; exit 1; }
            echo "// ???~~~" > larga.js
            for i in $(seq 40); do echo "// línea $i: ñandú, acción y canción"; done >> larga.js
            echo 'note("c e g").s("piano").room(0.5) // ¿sí? ~>>' >> larga.js
            # Su base64 lleva + y / (y =): los tres tienen que salir escapados.
            [ "$(base64 -w0 larga.js | tr -dc '+/=' | fold -w1 | sort -u | tr -d '\n')" = "+/=" ] || { echo "strudel-url: la prueba no tiene + / ="; exit 1; }
            url=$(${e.strudelUrl}/bin/strudel-url larga.js)
            case "''${url#*#}" in *[!A-Za-z0-9%]*) echo "strudel-url: el enlace lleva caracteres sin escapar"; exit 1 ;; esac
            printf '%s' "''${url#*#}" | sed 's/%2B/+/g; s|%2F|/|g; s/%3D/=/g' | base64 -d > vuelta.js
            cmp larga.js vuelta.js || { echo "strudel-url: el código no vuelve entero"; exit 1; }
            echo "strudel-url: el enlace de s(\"bd sd\") es el de Strudel y uno largo con tildes vuelve entero"
            touch $out
          '';
          # .#teclado: de listas de puertos de mentira (PipeWire y a2jmidid), elige el teclado y no el «Midi Through»
          # ni el MIDI de SuperDirt; el enlace va solo a CAPA:events-in (con el sufijo del plato); una capa que no
          # existe sale con 2; y sin teclado (aquí no hay PipeWire), sale con 1 y lo dice, sin dejar nada detrás.
          teclado = pkgs.runCommand "teclado" { } ''
            t=${e.teclado}/bin/teclado
            mal() { echo "teclado: $*"; exit 1; }
            cat > pw <<'L'
          SuperCollider:out_1
          Midi-Bridge:Midi Through:(capture_0) Midi Through Port-0
          Midi-Bridge:SuperCollider:(capture_0) out0
          Midi-Bridge:Teclado Ejemplo 32:(capture_0) Teclado Ejemplo 32 MIDI 1
          Midi-Bridge:Otro Mando:(capture_0) Otro Mando MIDI 1
          limitador:Output L
          L
            sed -i 's/^ *//' pw
            [ "$($t --elegir < pw)" = "Midi-Bridge:Teclado Ejemplo 32:(capture_0) Teclado Ejemplo 32 MIDI 1" ] || mal "elige «$($t --elegir < pw)»"
            [ "$(ESTUDIO_TECLADO=mando $t --elegir < pw)" = "Midi-Bridge:Otro Mando:(capture_0) Otro Mando MIDI 1" ] || mal "ESTUDIO_TECLADO no elige"
            printf '%s\n' 'a2j:Midi Through [14] (capture): Midi Through Port-0' 'a2j:SuperCollider [130] (capture): out0' \
              'a2j:Teclado Ejemplo 32 [24] (capture): Teclado Ejemplo 32 MIDI 1' > a2j
            [ "$($t --elegir < a2j)" = "a2j:Teclado Ejemplo 32 [24] (capture): Teclado Ejemplo 32 MIDI 1" ] || mal "a2j: elige «$($t --elegir < a2j)»"
            grep -iE 'through|supercollider' pw > sin
            if $t --elegir < sin; then mal "elige el Midi Through o el de SuperDirt"; fi
            [ "$($t --enlace < pw)" = "Midi-Bridge:Teclado Ejemplo 32:(capture_0) Teclado Ejemplo 32 MIDI 1 -> arpegio:events-in" ] || mal "sin capa: «$($t --enlace < pw)»"
            [ "$(ESTUDIO_PLATO=b $t --enlace bajo < pw)" = "Midi-Bridge:Teclado Ejemplo 32:(capture_0) Teclado Ejemplo 32 MIDI 1 -> bajo-b:events-in" ] || mal "plato b: «$(ESTUDIO_PLATO=b $t --enlace bajo < pw)»"
            if $t --enlace tuba < pw 2>err; then mal "acepta una capa que no existe"; else [ $? -eq 2 ] && grep -q "no está" err || mal "capa que no existe: $(cat err)"; fi
            # Con un pw-link de mentira (la lista de antes y un registro): enlaza el teclado solo a melodia:events-in
            # y, al salir, quita ese enlace y ningún otro.
            cat > pwfalso <<FALSO
          #!${pkgs.bash}/bin/bash
          if [ "\$1" = -o ]; then cat $PWD/pw; exit 0; fi
          printf '%s|' "\$@" >> $PWD/registro; echo >> $PWD/registro
          FALSO
            sed -i 's/^ *//' pwfalso; chmod +x pwfalso
            ESTUDIO_TECLADO_PWLINK=$PWD/pwfalso $t melodia 2>salida &
            tp=$!
            for i in $(seq 50); do [ -s registro ] && break; sleep 0.1; done
            kill -TERM $tp; wait $tp || true
            teclado="Midi-Bridge:Teclado Ejemplo 32:(capture_0) Teclado Ejemplo 32 MIDI 1"
            grep -qxF "$teclado|melodia:events-in|" registro || mal "no enlaza a melodia: $(cat registro)"
            [ "$(tail -n 1 registro)" = "-d|$teclado|melodia:events-in|" ] || mal "al salir no quita su enlace: $(cat registro)"
            [ "$(grep -vxF "$teclado|melodia:events-in|" registro | grep -cv '^-d|')" = 0 ] || mal "enlaza otra cosa: $(cat registro)"
            grep -q "desenchufado de melodia" salida || mal "al salir no lo dice: $(cat salida)"
            export HOME=$TMPDIR XDG_RUNTIME_DIR=$TMPDIR PIPEWIRE_REMOTE=ninguno
            if timeout 20 $t melodia 2>err; then mal "sin teclado sale con 0"; else r=$?; [ $r -eq 1 ] && grep -q "no hay ningún teclado" err || mal "sin teclado: $r, $(cat err)"; fi
            echo "teclado: elige el teclado (PipeWire y a2j), enlaza solo a la capa (y al plato), al salir quita su enlace y, sin teclado, sale con 1 y lo dice"
            touch $out
          '';
          # Las canciones son los tests del proyecto: cada .tidal evalúa, sin sonar (en el sandbox no hay audio).
          canciones = pkgs.runCommand "canciones" { } ''
            export HOME=$TMPDIR
            cd ${self}
            ${e.comprobar}/bin/comprobar
            touch $out
          '';
          # El editor (Spacemacs con todas sus capas) arranca sin red: todo lo que usa lo da Nix, nada de ELPA.
          editor = pkgs.runCommand "editor-spacemacs" { } ''
            export HOME=$TMPDIR/casa XDG_CACHE_HOME=$TMPDIR/cache ESTUDIO_DATOS=$TMPDIR/datos
            mkdir -p $HOME
            cp -r ${self} proyecto && chmod -R u+w proyecto && cd proyecto
            ${e.editor}/bin/editor --comprobar 2>$TMPDIR/errores | tee $TMPDIR/salida
            # Al arrancar, nada de «Loading /ruta/...» en la línea de mensajes: en un directo enseñaría la ruta del
            # proyecto (con el usuario). En batch, lo que saldría en ella va a stderr.
            if grep "^Loading /" $TMPDIR/errores; then echo "editor: la línea de mensajes enseña rutas al arrancar"; exit 1; fi
            echo "editor: la línea de mensajes no enseña rutas al arrancar" | tee -a $TMPDIR/salida
            grep -q "editor: bajado de ELPA: nada" $TMPDIR/salida
            grep -q "editor: sin instalar: nada" $TMPDIR/salida
            cp $TMPDIR/salida $out
          '';
          # El directo, en seco: la escena, el perfil de cada calidad, --emitir y el servicio enlazado sin que la
          # clave salga nunca.
          directo = pkgs.runCommand "directo" { } ''
            export HOME=$TMPDIR/casa
            cd ${self}
            d=${e.directo}/bin/directo
            $d --comprobar | tee $TMPDIR/a
            grep -qF "directo: perfil de OBS: OutputCX=1280 OutputCY=720 VBitrate=3000 ABitrate=160" $TMPDIR/a
            grep -qF "directo: sin --emitir: el botón de emitir lo pulsa quien emite" $TMPDIR/a
            # El subtítulo: OBS lo lee de .data/subtitulo.txt, que es la cabecera del último cambio sin los «--» (y
            # sin la línea que la cierra ni lo de después).
            grep -q "^directo: texto «Subtítulo»: el subtítulo, de .*/subtitulo.txt" $TMPDIR/a || { echo "directo: sin subtítulo"; exit 1; }
            # El chat: sin canal, no sale; con canal, su ventana aparte de Twitch y nada más. La zona, dentro de la pantalla.
            grep -qF "directo: sin chat" $TMPDIR/a || { echo "directo: chat sin canal"; exit 1; }
            ESTUDIO_TWITCH_CANAL=canal_de_prueba $d --comprobar > $TMPDIR/chat
            grep -qF "directo: navegador «Chat»: el chat de Twitch (https://www.twitch.tv/popout/canal_de_prueba/chat?popout=), solo lectura y sin sonido" $TMPDIR/chat ||
              { echo "directo: sin chat con canal"; cat $TMPDIR/chat; exit 1; }
            if ESTUDIO_TWITCH_CANAL='x/../../otra' $d --comprobar | grep -q navegador; then echo "directo: acepta un canal raro"; exit 1; fi
            ESTUDIO_DIRECTO_ZONA=0,0,960,540 $d --comprobar > /dev/null || { echo "directo: no acepta una zona buena"; exit 1; }
            if ESTUDIO_DIRECTO_ZONA=0,0,4000,10 $d --comprobar > /dev/null 2>&1; then echo "directo: acepta una zona fuera"; exit 1; fi
            printf '%s\n' '-- ═══ λAMBDA · en directo · 21:05 ═══' '--' '-- Entra el bajo.' '--   Filtro que se abre.' '--' \
              '-- bajo' 'p "bajo" $ s "x"' > $TMPDIR/cambio.tidal
            printf '%s\n' 'λAMBDA · en directo · 21:05' 'Entra el bajo.' '  Filtro que se abre.' > $TMPDIR/cambio.espera
            $d --subtitulo $TMPDIR/cambio.tidal > $TMPDIR/cambio.sale
            cmp -s $TMPDIR/cambio.sale $TMPDIR/cambio.espera || { echo "directo: subtítulo:"; cat $TMPDIR/cambio.sale; exit 1; }
            echo 'd1 $ s "bd"' > $TMPDIR/sin.tidal
            [ -z "$($d --subtitulo $TMPDIR/sin.tidal)" ] || { echo "directo: subtítulo sin cabecera"; exit 1; }
            if grep -q -- "--startstreaming" $TMPDIR/a; then echo "directo: emite sin --emitir"; exit 1; fi
            ESTUDIO_DIRECTO_CALIDAD=1080p $d --comprobar --emitir | tee $TMPDIR/b
            grep -qF "directo: perfil de OBS: OutputCX=1920 OutputCY=1080 VBitrate=6000 ABitrate=160" $TMPDIR/b
            grep -qF "directo: --emitir: OBS empieza a emitir solo al abrirse (--startstreaming)" $TMPDIR/b
            grep -q "^directo: OBS se abriría con: --multi .* --startstreaming$" $TMPDIR/b
            echo '{ "type": "rtmp_common", "settings": { "service": "Twitch", "key": "CLAVE-DE-MENTIRA" } }' > $TMPDIR/servicio.json
            ESTUDIO_TWITCH_SERVICIO=$TMPDIR/servicio.json ESTUDIO_DIRECTO_CALIDAD=480p ESTUDIO_DIRECTO_VIDEO_KBPS=1200 \
              $d --comprobar | tee $TMPDIR/c
            grep -qF "directo: perfil de OBS: OutputCX=854 OutputCY=480 VBitrate=1200 ABitrate=160" $TMPDIR/c
            grep -qF "directo: servicio de OBS: enlace a $TMPDIR/servicio.json" $TMPDIR/c
            if grep -q CLAVE-DE-MENTIRA $TMPDIR/c; then echo "directo: la clave sale en la salida"; exit 1; fi
            if ESTUDIO_DIRECTO_CALIDAD=4k $d --comprobar > /dev/null 2>&1; then echo "directo: acepta 4k"; exit 1; fi
            if $d --comprobar --ensayo --emitir > /dev/null 2>&1; then echo "directo: acepta --ensayo con --emitir"; exit 1; fi
            # projectM: con los presets del flake (si no, solo el logo), en orden aleatorio, cada 20 s
            # (ESTUDIO_DIRECTO_PRESET_S lo cambia); y oyendo solo la fuente del directo: el plan de cables, con listas
            # de «pw-link -l» de mentira, quita el micro que PipeWire le enchufa y le pone estudio-directo.
            grep -q "^directo: projectM se abriría con: .*--presetPath=/nix/store/[^ ]*/share/projectM/presets .*--shuffleEnabled=1 --presetDuration=20 " $TMPDIR/a ||
              { echo "directo: projectM sin presets, sin aleatorio o sin 20 s"; exit 1; }
            grep -q "^directo: projectM: [1-9][0-9]* presets en /nix/store/" $TMPDIR/a || { echo "directo: no hay presets de projectM"; exit 1; }
            ESTUDIO_DIRECTO_PRESET_S=45 $d --comprobar > $TMPDIR/p45; grep -q -- "--presetDuration=45 " $TMPDIR/p45 || { echo "directo: ESTUDIO_DIRECTO_PRESET_S no cambia la duración"; exit 1; }
            if ESTUDIO_DIRECTO_PRESET_S=mucho $d --comprobar > /dev/null 2>&1; then echo "directo: acepta una duración que no es un número"; exit 1; fi
            T=$'\t'
            printf '%s\n' 'estudio-directo:capture_FL' 'estudio-directo:capture_FR' 'alsa_input.usb-Micro:capture_MONO' \
              '  |-> projectMSDL:input_MONO' 'projectMSDL:input_MONO' '  |<- alsa_input.usb-Micro:capture_MONO' > $TMPDIR/mono.txt
            $d --plan-projectm $TMPDIR/mono.txt | sort > $TMPDIR/mono.plan
            printf '%s\n' "+''${T}estudio-directo:capture_FL''${T}projectMSDL:input_MONO" "+''${T}estudio-directo:capture_FR''${T}projectMSDL:input_MONO" \
              "-''${T}alsa_input.usb-Micro:capture_MONO''${T}projectMSDL:input_MONO" | sort > $TMPDIR/mono.espera
            cmp -s $TMPDIR/mono.plan $TMPDIR/mono.espera || { echo "directo: plan de projectM (mono, con el micro enchufado):"; cat $TMPDIR/mono.plan; exit 1; }
            printf '%s\n' 'estudio-directo:capture_FL' '  |-> projectMSDL:input_FL' 'estudio-directo:capture_FR' 'projectMSDL:input_FL' \
              '  |<- estudio-directo:capture_FL' 'projectMSDL:input_FR' > $TMPDIR/estereo.txt
            [ "$($d --plan-projectm $TMPDIR/estereo.txt)" = "+''${T}estudio-directo:capture_FR''${T}projectMSDL:input_FR" ] ||
              { echo "directo: plan de projectM (estéreo):"; $d --plan-projectm $TMPDIR/estereo.txt; exit 1; }
            printf '%s\n' 'estudio-directo:capture_FL' '  |-> projectMSDL:input_MONO' 'estudio-directo:capture_FR' '  |-> projectMSDL:input_MONO' \
              'projectMSDL:input_MONO' '  |<- estudio-directo:capture_FL' '  |<- estudio-directo:capture_FR' > $TMPDIR/bien.txt
            [ -z "$($d --plan-projectm $TMPDIR/bien.txt)" ] || { echo "directo: toca cables que ya están bien"; exit 1; }
            echo "directo: projectM, con presets del flake cada 20 s, y oyendo solo estudio-directo (el micro, fuera)"
            cat $TMPDIR/a $TMPDIR/b $TMPDIR/c > $out
          '';
          # Los platos (estudio/plato.sh): el a, el estudio de siempre; el b, +100 en cada puerto, su carpeta y «-b» en
          # JACK; lo fijado a mano se respeta y lo heredado del otro plato se recalcula.
          platos = pkgs.runCommand "platos" { nativeBuildInputs = [ pkgs.git ]; } ''
            mkdir proyecto && cd proyecto
            plato() { env -i PATH="$PATH" "$@" ${pkgs.bash}/bin/bash -c 'source ${./estudio/plato.sh}; echo "$ESTUDIO_PUERTO $ESTUDIO_PUERTO_SCSYNTH $ESTUDIO_PUERTO_TIDAL $ESTUDIO_PUERTO_RACK $ESTUDIO_SC_JACK ''${ESTUDIO_DATA#"$PWD"/}"'; }
            espera() { if [ "$1" = "$2" ]; then echo "platos: $3: $1"; else echo "platos: $3: «$1», y tenía que ser «$2»"; exit 1; fi; }
            espera "$(plato)" "57120 57110 6010 22752 SuperCollider .data" "el a, por defecto"
            espera "$(plato ESTUDIO_PLATO=b)" "57220 57210 6110 22852 SuperCollider-b .data/plato-b" "el b"
            espera "$(plato ESTUDIO_PLATO=b ESTUDIO_PUERTO=57140)" "57140 57210 6110 22852 SuperCollider-b .data/plato-b" "el b con su puerto a mano"
            espera "$(plato ESTUDIO_PLATO=b ESTUDIO_PLATO_DE=a ESTUDIO_PUERTO=57120 ESTUDIO_DATA="$PWD/.data")" \
              "57220 57210 6110 22852 SuperCollider-b .data/plato-b" "el b lanzado desde el a"
            if plato ESTUDIO_PLATO=7 >/dev/null 2>&1; then echo "platos: acepta un plato que no es una letra"; exit 1; fi
            touch $out
          '';
          # El rack tiene sus plugins, sus capas tienen su patch y los cables nombran plugins del rack (sin sonar).
          rack = pkgs.runCommand "rack" { } ''
            cd ${self}
            ${e.rack}/bin/rack comprobar | tee $out
          '';
          # El estudio entero se construye (SuperDirt, Dirt-Samples, sc3-plugins, el editor y las herramientas).
          estudio = pkgs.symlinkJoin {
            name = "estudio";
            paths = [ e.superdirtArranque e.prueba e.tocar e.grabar e.editor e.editorSimple e.piano e.rack e.ide ];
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
            ] ++ e.herramientasTerminal ++ e.herramientasGraficas;
          };
        });
    };
}

;;; init.el --- el editor del estudio: Spacemacs, con la configuración del proyecto  -*- lexical-binding: t; -*-
;;
;; Lo lanza «nix run .#editor». Es Spacemacs de verdad, fijado en el flake (su rev y su hash), con este fichero de
;; configuración (SPACEMACSDIR apunta aquí; el ~/.spacemacs de nadie entra) y la capa propia `estudio'
;; (layers/estudio/). Los paquetes de las capas los da Nix (emacsWithPackages en el flake): Spacemacs no baja nada.
;; Lo que escribe (la caché, el elpa vacío) va a .data/spacemacs/ del proyecto, nunca al HOME.
;;
;; Para quien no ha visto Emacs nunca, cuatro teclas que valen en cualquier sitio:
;;   F5  toca la canción entera       F6  toca el bloque del cursor
;;   F8  para todo (hush)             F1  la ayuda
;; Los .tidal se abren escribiendo (modo insert). Esc pasa al modo normal, donde SPC abre el menú de Spacemacs;
;; escribiendo, M-m. En una canción, SPC m (o la coma): p tocar, b bloque, l línea, s parar, t arrancar Tidal.
;; ESTUDIO_EVIL=0: Spacemacs en estilo emacs (sin teclas de vim; el menú en M-m).

(defun dotspacemacs/layers ()
  "Las capas: la distribución entera de Spacemacs y la del estudio."
  (setq-default
   dotspacemacs-distribution 'spacemacs
   dotspacemacs-enable-lazy-installation nil
   dotspacemacs-configuration-layer-path (list (concat dotspacemacs-directory "layers/"))
   dotspacemacs-configuration-layers '(estudio)
   ;; Los iconos de la portada (y de la lista de canciones).
   dotspacemacs-additional-packages '(nerd-icons)
   dotspacemacs-frozen-packages '()
   ;; Fuera lo que no está en nixpkgs (Spacemacs lo bajaría de GitHub con quelpa) y lo que no hace falta aquí.
   dotspacemacs-excluded-packages '()
   ;; Solo lo que usan las capas; y nada que bajar: si falta algo, se ve en --comprobar.
   dotspacemacs-install-packages 'used-only))

(defun dotspacemacs/init ()
  "Cómo se ve y cómo arranca."
  (setq-default
   dotspacemacs-elpa-timeout 5
   dotspacemacs-use-spacelpa nil
   dotspacemacs-check-for-update nil
   dotspacemacs-editing-style (if (equal (getenv "ESTUDIO_EVIL") "0") 'emacs 'vim)
   dotspacemacs-startup-buffer-show-version t
   dotspacemacs-startup-banner (concat dotspacemacs-directory "banner.svg")
   dotspacemacs-startup-banner-scale 0.8
   dotspacemacs-startup-lists '((recents . 5))
   dotspacemacs-startup-buffer-responsive t
   dotspacemacs-show-startup-list-numbers t
   dotspacemacs-startup-buffer-show-icons t
   dotspacemacs-default-icons-font 'nerd-icons
   dotspacemacs-scratch-mode 'text-mode
   dotspacemacs-themes '(spacemacs-dark spacemacs-light)
   dotspacemacs-mode-line-theme '(spacemacs :separator wave :separator-scale 1.5)
   dotspacemacs-colorize-cursor-according-to-state t
   dotspacemacs-default-font '("JetBrains Mono" :size 13.0 :weight normal :width normal)
   dotspacemacs-leader-key "SPC"
   dotspacemacs-emacs-command-key "SPC"
   dotspacemacs-ex-command-key ":"
   dotspacemacs-emacs-leader-key "M-m"
   dotspacemacs-major-mode-leader-key ","
   dotspacemacs-major-mode-emacs-leader-key "C-M-m"
   dotspacemacs-which-key-delay 0.4
   dotspacemacs-loading-progress-bar t
   dotspacemacs-maximized-at-startup t
   dotspacemacs-mode-line-unicode-symbols t
   dotspacemacs-line-numbers t
   dotspacemacs-folding-method 'evil
   dotspacemacs-highlight-delimiters 'all
   ;; Sin servidor: el estudio no se mete con el Emacs (ni el demonio) de nadie.
   dotspacemacs-enable-server nil
   dotspacemacs-persistent-server nil
   dotspacemacs-undo-system 'undo-redo
   dotspacemacs-frame-title-format "Estudio · %b"
   dotspacemacs-show-trailing-whitespace t
   dotspacemacs-byte-compile nil))

(defun dotspacemacs/user-env ()
  "Sin leer el entorno del shell de nadie: el del editor lo pone el flake."
  nil)

(defun dotspacemacs/user-init ()
  "Antes de las capas: el título de la portada."
  (setq spacemacs-buffer-logo-title "[E S T U D I O]")
  ;; Al arrancar, Spacemacs avisa de que no busca versión nueva («Skipping check for new version (reason: dotfile)»):
  ;; no la busca (dotspacemacs-check-for-update nil) y tampoco lo dice. A mano (con C-u) sí la busca.
  (advice-add (quote spacemacs/check-for-new-version) :before-until
              (lambda (force &rest _) (not force))
              (quote ((name . estudio-sin-aviso-de-version)))))

(defun dotspacemacs/user-load ()
  "Nada al cargar un volcado."
  nil)

(defun dotspacemacs/user-config ()
  "Después de las capas: lo del estudio (estudio.el, junto a esta carpeta) y su portada."
  (load (expand-file-name "../estudio.el" dotspacemacs-directory) nil t)
  (estudio-spacemacs-configurar))

;;; init.el termina aquí

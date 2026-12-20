;;; funcs.el --- la capa del estudio: la portada, la ayuda y --comprobar en Spacemacs  -*- lexical-binding: t; -*-
;;
;; Lo que se llama desde dotspacemacs/user-config, con estudio.el ya cargado (`estudio-spacemacs-configurar').

(defconst estudio-spacemacs-texto-ayuda
  "Ayuda del estudio

Teclas que valen en cualquier sitio
  F5   tocar la canción entera (la guarda antes)
  F6   tocar el bloque del cursor (las líneas entre dos líneas en blanco)
  F8   parar todo
  F1   esta ayuda

Escribir
  Al abrir una canción ya puedes escribir: es como cualquier editor.
  F5 guarda y toca.
  Esc pasa al «modo normal» (el de las teclas de vim); i vuelve a escribir.
  El color del cursor y de la barra de abajo dice en qué modo estás.

El menú de Spacemacs
  En modo normal:  SPC        Escribiendo:  M-m (Alt+m)
  Espera un momento tras pulsarlo y salen todas las opciones.
  SPC p f      buscar un fichero del proyecto     SPC f f   abrir un fichero
  SPC f s      guardar                            SPC b b   cambiar de buffer
  SPC b h      volver a la portada                SPC 1…9   ir a la ventana 1…9
  SPC q q      salir
  SPC m (o la coma) en una canción:
    p tocar la canción · b tocar el bloque · l mandar la línea
    s parar · t arrancar Tidal

Sin las teclas de vim
  ESTUDIO_EVIL=0 nix run .#editor: Spacemacs en estilo emacs; el menú, en M-m.
  Y si Spacemacs no arranca: nix run .#editor-simple, el editor sencillo.

Para que suene
  El sonido lo hace SuperDirt: en otra terminal, nix run .#dev (la portada dice si está levantado).
  El Tidal del editor arranca solo al abrir una canción; su salida, en la ventana de abajo.

Pulsa q para cerrar esta ayuda."
  "La ayuda (F1) del editor de Spacemacs.")

(defvar estudio-spacemacs--estado nil "Si el estudio estaba levantado la última vez que se pintó la portada.")

(defun estudio-spacemacs--icono (nombre texto)
  "El icono NOMBRE de nerd-icons (md) si se puede; si no, TEXTO."
  (if (and (display-graphic-p) (fboundp 'nerd-icons-mdicon))
      (nerd-icons-mdicon nombre :face 'font-lock-keyword-face)
    texto))

(defun estudio-spacemacs--insertar-portada ()
  "Inserta en el buffer actual lo del estudio: las canciones (numeradas, clicables), el estudio y las teclas."
  (let ((canciones (estudio-canciones)))
    (insert (spacemacs-buffer||propertize-heading
             (estudio-spacemacs--icono "nf-md-music" "") "Canciones:" "c"))
    (if (null canciones)
        (insert "\n    Todavía no hay ninguna: SPC f f y un nombre acabado en .tidal")
      (dolist (c canciones)
        (insert "\n    "
                (format "%2s " (number-to-string spacemacs-buffer--startup-list-nr))
                " " (estudio-spacemacs--icono "nf-md-music_note" "♪") " ")
        (widget-create 'push-button
                       :action `(lambda (&rest _) (estudio-abrir-cancion ,c))
                       :mouse-face 'highlight :follow-link "\C-m"
                       :button-prefix "" :button-suffix "" :button-face nil
                       :format "%[%t%]" c)
        (setq spacemacs-buffer--startup-list-nr (1+ spacemacs-buffer--startup-list-nr))))
    (spacemacs-buffer||add-shortcut "c" "Canciones:")
    (insert spacemacs-buffer-list-separator)
    (setq estudio-spacemacs--estado (estudio-levantado-p))
    (insert (spacemacs-buffer||propertize-heading
             (estudio-spacemacs--icono "nf-md-speaker" "") "Estudio:" "e"))
    (insert "\n      "
            (if estudio-spacemacs--estado
                (concat (propertize "● levantado" 'face 'success) ": F5 suena")
              (concat (propertize "○ apagado" 'face 'warning)
                      ": para que suene, en otra terminal: nix run .#dev")))
    (insert spacemacs-buffer-list-separator)
    (insert (spacemacs-buffer||propertize-heading
             (estudio-spacemacs--icono "nf-md-piano" "") "Instrumentos:" "i"))
    (let ((i 0))
      (dolist (c (estudio-instrumentos))
        (insert "\n      " (propertize (format "%-9s" (car c)) 'face 'font-lock-function-name-face)
                (propertize (format "%-30s" (format "s \"%s\" (midichan %d)" (car c) i)) 'face 'font-lock-string-face)
                (cdr c))
        (setq i (1+ i))))
    (insert "\n      " (propertize "otro patch: # progNum N (la lista: nix run .#rack -- --comprobar); el rack a la vista: nix run .#rack"
                                  'face 'shadow))
    (insert spacemacs-buffer-list-separator)
    (insert (spacemacs-buffer||propertize-heading
             (estudio-spacemacs--icono "nf-md-keyboard" "") "Teclas:" "t"))
    (dolist (k '(("F5" . "tocar la canción entera") ("F6" . "tocar el bloque del cursor")
                 ("F8" . "parar todo") ("F1" . "ayuda")
                 ("SPC" . "el menú (escribiendo, M-m)") ("SPC m" . "en una canción: p b l s t")))
      (insert "\n      " (propertize (format "%-6s" (car k)) 'face 'font-lock-constant-face) (cdr k)))
    (insert spacemacs-buffer-list-separator)))

(defun estudio-spacemacs--portada (_lo-de-spacemacs)
  "En lugar de las listas de la portada de Spacemacs: los avisos, lo del estudio (las canciones llevan los números
1, 2…) y los recientes, que siguen la cuenta. La de Spacemacs empezaría otra vez en 1."
  (setq spacemacs-buffer--startup-list-nr 1)
  (when (bound-and-true-p spacemacs-initialized)
    (spacemacs-buffer//insert-errors)
    (spacemacs-buffer//insert-warnings))
  (estudio-spacemacs--insertar-portada)
  (spacemacs-buffer//insert-recent-files 5))

(defun estudio-spacemacs--vigilar-estudio ()
  "Si el estudio se levanta o se apaga con la portada a la vista, la vuelve a pintar."
  (let ((b (get-buffer spacemacs-buffer-name)))
    (when (and b (get-buffer-window b) (not (eq (estudio-levantado-p) estudio-spacemacs--estado)))
      (with-current-buffer b (spacemacs-buffer/refresh)))))

(defun estudio-spacemacs-configurar ()
  "Lo del estudio en Spacemacs: teclas de función, la ayuda, la portada y los .tidal escribiendo."
  (setq estudio-texto-ayuda estudio-spacemacs-texto-ayuda)
  (estudio-poner-teclas-de-funcion)
  (when (eq dotspacemacs-editing-style 'vim)
    (evil-set-initial-state 'tidal-mode 'insert))
  (advice-add 'spacemacs-buffer//do-insert-startupify-lists :around #'estudio-spacemacs--portada)
  (unless noninteractive
    (run-with-idle-timer 3 t #'estudio-spacemacs--vigilar-estudio)))

;;; --comprobar

(defun estudio-spacemacs-comprobar ()
  "Lo que hace «nix run .#editor -- --comprobar»: qué ha cargado, qué hace cada tecla, qué pinta la portada y qué
ha bajado de ELPA (nada: lo da Nix). Sale con 1 si algo no ha cargado."
  ;; En --batch, Spacemacs deja dotspacemacs/user-config para emacs-startup-hook, que corre después de este -f.
  (unless (featurep 'estudio) (run-hooks 'emacs-startup-hook))
  (let ((bien t)
        (evil (eq dotspacemacs-editing-style 'vim)))
    (princ (format "\neditor: spacemacs %s\n" spacemacs-version))
    (princ (format "editor: tidal-mode %s\n" (if (featurep 'tidal) "cargado" "NO cargado")))
    (unless (featurep 'tidal) (setq bien nil))
    (dolist (p (append '((spacemacs-theme . spacemacs-dark) (spaceline . spaceline) (winum . winum)
                         (nerd-icons . nerd-icons) (which-key . which-key) (helm . helm)
                         (rainbow-delimiters . rainbow-delimiters))
                       (and evil '((evil . evil)))))
      (let ((ok (if (eq (car p) 'spacemacs-theme)
                    (memq 'spacemacs-dark custom-enabled-themes)
                  (or (featurep (cdr p)) (ignore-errors (require (cdr p)))))))
        (princ (format "editor: paquete %s %s\n" (car p) (if ok "cargado" "NO cargado")))
        (unless ok (setq bien nil))))
    ;; Al arrancar no dice nada de buscar versión nueva (ni la busca).
    (let ((m nil))
      (cl-letf (((symbol-function (quote message)) (lambda (f &rest a) (setq m (and f (apply (function format) f a))))))
        (spacemacs/check-for-new-version nil))
      (princ (format "editor: aviso de versión al arrancar: %s\n" (or m "ninguno")))
      (when m (setq bien nil)))
    (princ (format "editor: tema %s\n" (mapconcat #'symbol-name custom-enabled-themes " ")))
    (princ (if evil
               "editor: evil encendido (los .tidal se abren escribiendo; Esc y SPC para el menú)\n"
             "editor: evil apagado (ESTUDIO_EVIL=0: Spacemacs en estilo emacs, el menú en M-m)\n"))
    (unless (estudio-comprobar-comun (if evil "SPC" "C-M-m") evil) (setq bien nil))
    ;; La portada: lo que pinta la de Spacemacs de verdad (con el consejo puesto, lleva las canciones).
    (let ((texto (with-temp-buffer
                   (condition-case e (spacemacs-buffer//do-insert-startupify-lists)
                     (error (princ (format "editor: la portada falla: %S\n" e))))
                   (buffer-substring-no-properties (point-min) (point-max)))))
      (dolist (c (estudio-canciones))
        (when (string-match-p (regexp-quote c) texto)
          (princ (format "editor: bienvenida (portada): %s\n" c))))
      (dolist (c (estudio-instrumentos))
        (when (string-match-p (regexp-quote (cdr c)) texto)
          (princ (format "editor: bienvenida (portada): instrumento %s %s\n" (car c) (cdr c)))))
      (princ (format "editor: bienvenida (portada): estudio %s\n"
                     (if (string-match-p "● levantado" texto) "levantado" "apagado"))))
    ;; Lo que usan las capas y no está instalado (sin red, Spacemacs no puede bajarlo): debe ser nada.
    (let ((faltan (configuration-layer//get-to-install-packages
                   (configuration-layer//filter-distant-packages
                    configuration-layer--used-packages t
                    (lambda (pkg) (not (oref pkg lazy-install)))))))
      (princ (format "editor: sin instalar: %s\n"
                     (if faltan (mapconcat #'symbol-name faltan " ") "nada")))
      (when faltan (setq bien nil)))
    ;; Lo bajado de ELPA: debe estar vacío (todo lo da Nix).
    (let ((bajados (and (file-directory-p package-user-dir)
                        (seq-remove (lambda (d) (member d '("." ".." "archives" "gnupg")))
                                    (directory-files package-user-dir)))))
      (princ (format "editor: bajado de ELPA: %s\n" (if bajados (string-join bajados " ") "nada"))))
    (kill-emacs (if bien 0 1))))

;;; funcs.el termina aquí

;;; init.el --- el editor del estudio: un Emacs con el aire de Doom y tidal-mode  -*- lexical-binding: t; -*-
;;
;; Lo lanza «nix run .#editor». No lee la configuración de nadie (-q): solo esto y los .el del proyecto. Los paquetes
;; (doom-themes, doom-modeline, evil, general, vertico…) los pone el flake; which-key viene con Emacs. Es del proyecto:
;; cámbialo a tu gusto (el de estudio/ del árbol de trabajo manda sobre el del flake, sin reconstruir).
;;
;; Para quien no ha visto Emacs nunca, cuatro teclas que valen en cualquier sitio:
;;   F5  toca la canción entera       F6  toca el bloque del cursor
;;   F8  para todo (hush)             F1  la ayuda
;; Los .tidal se abren escribiendo (evil en modo insert). Esc pasa al modo normal, donde SPC abre el menú (como en
;; Doom); escribiendo, el menú es M-SPC. ESTUDIO_EVIL=0 quita evil: un Emacs de los de siempre, con el menú en M-SPC.
;;
;; - Al abrir un .tidal, Tidal arranca solo (el ghci con tidal del estudio y su BootTidal.hs) si no estaba.
;; - De tidal.el siguen valiendo C-c C-s (arrancar Tidal), C-c C-c (manda UNA línea), C-c C-e (manda el bloque, el
;;   párrafo entero en un solo :{ :}) y C-c C-h (hush).
;; - SuperDirt (el sonido) va aparte: «nix run .#dev» lo levanta en su panel. La bienvenida dice si está levantado.
;; - Carga los .el de las carpetas de ESTUDIO_EL (separadas por «:»; por defecto, herramientas/).

(setq inhibit-startup-screen t
      make-backup-files nil
      auto-save-default nil
      create-lockfiles nil
      ring-bell-function #'ignore
      use-short-answers t
      frame-title-format "Estudio")
;; La ventana, a pantalla completa (la modeline, abajo, siempre a la vista).
(add-to-list 'default-frame-alist '(fullscreen . maximized))

;;; Los paquetes: si alguno falta (otro Emacs), el editor sigue sin él y --comprobar lo dice.

;; Con --batch (--comprobar) Emacs no activa los paquetes ni carga sus autoloads: tidal-mode llama a
;; interactive-haskell-mode (un autoload de haskell-mode) y moriría con «void-function».
(package-activate-all)

(defvar estudio-paquetes-fallidos nil "Los paquetes que no han cargado, con su error.")

(defun estudio--requiere (paquete)
  "Carga PAQUETE; si no está, lo apunta y devuelve nil (el editor sigue sin él)."
  (condition-case err (require paquete)
    (error (push (cons paquete (error-message-string err)) estudio-paquetes-fallidos) nil)))

(defvar estudio-evil (not (equal (getenv "ESTUDIO_EVIL") "0"))
  "Si el editor usa evil (las teclas de vim, como Doom). ESTUDIO_EVIL=0 lo apaga.")

;;; El aspecto de Doom.

(menu-bar-mode -1)
(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))

(defun estudio--hay-fuente (familia)
  "Si FAMILIA está instalada (solo con pantalla)."
  (and (display-graphic-p) (find-font (font-spec :family familia))))

;; El flake trae JetBrains Mono y los iconos (Symbols Nerd Font Mono) por FONTCONFIG_FILE; si no están, lo que haya.
(when (estudio--hay-fuente "JetBrains Mono")
  (set-face-attribute 'default nil :family "JetBrains Mono" :height 130))

(when (estudio--requiere 'doom-themes)
  (load-theme 'doom-one t))

(when (estudio--requiere 'doom-modeline)
  ;; Sin la fuente de iconos, la modeline va sin iconos en vez de pintar cuadritos.
  (setq doom-modeline-icon (and (estudio--hay-fuente "Symbols Nerd Font Mono") t)
        doom-modeline-buffer-encoding nil
        doom-modeline-modal-icon nil)
  (doom-modeline-mode 1))

(when (estudio--requiere 'rainbow-delimiters)
  (add-hook 'prog-mode-hook #'rainbow-delimiters-mode))
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'prog-mode-hook #'hl-line-mode)
(setq display-line-numbers-width 3)

;; Buscar ficheros y órdenes con la lista a la vista (vertico) y por trozos de palabra (orderless).
(when (estudio--requiere 'vertico) (vertico-mode 1))
(when (estudio--requiere 'orderless)
  (setq completion-styles '(orderless basic)))
(when (estudio--requiere 'marginalia) (marginalia-mode 1))

(when (estudio--requiere 'which-key)
  (setq which-key-idle-delay 0.3)
  (which-key-mode 1))

;;; Tidal.

;; tidal.el lee estas variables al cargarse (y pregunta la versión del intérprete): van antes del require.
(setq tidal-interpreter (or (getenv "ESTUDIO_GHCI") "ghci")
      tidal-boot-script-path (getenv "ESTUDIO_BOOT"))
(require 'tidal)
(add-to-list 'auto-mode-alist '("\\.tidal\\'" . tidal-mode))

(defun estudio-tidal-vivo-p ()
  "Si el Tidal del editor está arrancado."
  (and (comint-check-proc tidal-buffer) t))

(defun estudio-arrancar-tidal ()
  "Arranca Tidal (el ghci del estudio con BootTidal.hs) si no está arrancado. Su salida, en la ventana de al lado."
  (interactive)
  (if (estudio-tidal-vivo-p)
      (when (called-interactively-p 'any) (message "Tidal ya está arrancado"))
    (save-selected-window (tidal-start-haskell))
    (message "Tidal arrancando: en unos segundos está listo (F5 ya se puede pulsar: espera su turno)")))

(defun estudio--arrancar-al-abrir ()
  "En tidal-mode: arranca Tidal en cuanto se ve el fichero, para que F5 funcione a la primera."
  (when (and buffer-file-name (not noninteractive))
    (run-at-time 0.3 nil #'estudio-arrancar-tidal)))
(add-hook 'tidal-mode-hook #'estudio--arrancar-al-abrir)

;; La salida de Tidal, abajo y en un tercio de la pantalla: la canción manda.
(add-to-list 'display-buffer-alist
             '("\\`\\*tidal\\*\\'" (display-buffer-reuse-window display-buffer-at-bottom) (window-height . 0.3)))

(defun estudio--sentencias (texto)
  "TEXTO de Tidal en sentencias para ghci: cada una (la línea de la columna 0 y las sangradas que la siguen) en su
:{ :}. Juntas en un solo bloque, ghci da un error de tipos. Se saltan las líneas en blanco y los comentarios."
  (let (bloques actual)
    (dolist (l (split-string texto "\n"))
      (cond
       ((string-match-p "\\`[ \t]*\\'" l) nil)
       ((string-match-p "\\`[ \t]*--" l) nil)
       ((string-match-p "\\`[^ \t]" l)
        (when actual (push (nreverse actual) bloques))
        (setq actual (list l)))
       (t (push l actual))))
    (when actual (push (nreverse actual) bloques))
    (mapconcat (lambda (b) (concat ":{\n" (string-join b "\n") "\n:}")) (nreverse bloques) "\n")))

(defun estudio--cancion ()
  "El buffer de la canción: el actual si es un .tidal; si no, el último .tidal que se ha visto."
  (if (derived-mode-p 'tidal-mode)
      (current-buffer)
    (seq-find (lambda (b) (with-current-buffer b (derived-mode-p 'tidal-mode))) (buffer-list))))

(defmacro estudio--con-cancion (&rest cuerpo)
  "CUERPO en el buffer de la canción, con Tidal arrancado; si no hay canción abierta, lo dice."
  `(let ((b (estudio--cancion)))
     (if (not b)
         (message "Abre antes una canción (.tidal): en la bienvenida (F1 ayuda), o SPC f f")
       (with-current-buffer b
         (estudio-arrancar-tidal)
         ,@cuerpo))))

(defun estudio-tocar-cancion ()
  "Toca la canción entera desde el principio (F5, SPC m p). Usa `tocar-cancion' de herramientas/ si está cargado."
  (interactive)
  (estudio--con-cancion
   (if (fboundp 'tocar-cancion)
       (tocar-cancion)
     (when buffer-file-name (save-buffer))
     (tidal-send-string (estudio--sentencias (buffer-substring-no-properties (point-min) (point-max))))
     (message "Sonando: %s (F8 para parar)" (buffer-name)))))

(defun estudio-tocar-bloque ()
  "Toca el bloque donde está el cursor: el párrafo entre líneas en blanco (F6, SPC m b)."
  (interactive)
  (estudio--con-cancion
   (save-excursion
     (let ((fin (progn (forward-paragraph) (point)))
           (ini (progn (backward-paragraph) (point))))
       (tidal-send-string (estudio--sentencias (buffer-substring-no-properties ini fin)))
       (pulse-momentary-highlight-region ini fin)))
   (message "Sonando el bloque (F8 para parar)")))

(defun estudio-tocar-linea ()
  "Manda la línea del cursor (SPC m l); como C-c C-c de tidal.el."
  (interactive)
  (estudio--con-cancion (tidal-run-line)))

(defun estudio-parar ()
  "Para todo lo que suena (F8, SPC m s): hush."
  (interactive)
  (if (not (estudio-tidal-vivo-p))
      (message "Tidal no está arrancado: no suena nada desde aquí")
    (if (fboundp 'parar-cancion) (parar-cancion) (tidal-send-string "hush"))
    (message "Silencio")))

;;; Los .el del proyecto.

(defvar estudio-el-cargados nil "Los .el del proyecto que ha cargado el editor.")
(defvar estudio-el-fallidos nil "Los .el del proyecto que no han cargado, con su error.")

(defun estudio-cargar-el ()
  "Carga los .el de las carpetas de ESTUDIO_EL (relativas al proyecto)."
  (dolist (dir (split-string (or (getenv "ESTUDIO_EL") "herramientas") ":" t))
    (when (file-directory-p dir)
      (dolist (f (directory-files dir t "\\.el\\'"))
        (let ((rel (file-relative-name f)))
          (condition-case err
              (progn (load f nil t) (push rel estudio-el-cargados))
            (error (push (cons rel (error-message-string err)) estudio-el-fallidos)
                   (message "editor: %s no carga: %s" rel (error-message-string err)))))))))

;; Lo que el proyecto trae puede usar (require 'tidal-algo) entre sí: sus carpetas van al load-path.
(dolist (dir (split-string (or (getenv "ESTUDIO_EL") "herramientas") ":" t))
  (when (file-directory-p dir) (add-to-list 'load-path (expand-file-name dir))))
(estudio-cargar-el)

;;; La bienvenida y la ayuda.

(defvar estudio-raiz (file-name-as-directory default-directory)
  "La raíz del proyecto (el editor arranca en ella).")

(defun estudio-canciones ()
  "Los .tidal del proyecto, relativos a la raíz, sin mirar en las carpetas ocultas."
  (sort (mapcar (lambda (f) (file-relative-name f estudio-raiz))
                (directory-files-recursively
                 estudio-raiz "\\.tidal\\'" nil
                 (lambda (d) (not (string-prefix-p "." (file-name-nondirectory d))))))
        #'string<))

(defun estudio-levantado-p ()
  "Si el estudio («nix run .#dev») está levantado: su panel responde en .data/process-compose.sock."
  (let ((sock (expand-file-name ".data/process-compose.sock" estudio-raiz)))
    (and (file-exists-p sock)
         (condition-case nil
             ;; La ruta de un socket tiene un límite (unos 100 caracteres): si la absoluta se pasa, la relativa (el
             ;; editor arranca en la raíz).
             (progn (delete-process (make-network-process
                                     :name "estudio-sonda" :family 'local :noquery t
                                     :service (if (> (length sock) 100) ".data/process-compose.sock" sock)))
                    t)
           (error nil)))))

(defconst estudio-teclas
  '(("F5" . "tocar la canción entera")
    ("F6" . "tocar el bloque del cursor")
    ("F8" . "parar todo")
    ("F1" . "ayuda"))
  "Las teclas de función, para la bienvenida y la ayuda.")

(defface estudio-titulo '((t :inherit font-lock-keyword-face :weight bold :height 2.2))
  "El título de la bienvenida.")
(defface estudio-seccion '((t :inherit font-lock-function-name-face :weight bold :height 1.2))
  "Los títulos de sección de la bienvenida y la ayuda.")
(defface estudio-tecla '((t :inherit font-lock-constant-face :weight bold))
  "Una tecla en la bienvenida y la ayuda.")

(defun estudio-abrir-cancion (fichero)
  "Abre FICHERO (relativo a la raíz)."
  (find-file (expand-file-name fichero estudio-raiz)))

(defvar-local estudio--lista nil "Las canciones que enseña la bienvenida, en orden.")

(defun estudio--pinta-bienvenida ()
  "Pinta la bienvenida en el buffer actual."
  (let ((inhibit-read-only t)
        (linea (line-number-at-pos))
        (columna (current-column))
        (canciones (estudio-canciones)))
    (erase-buffer)
    (setq estudio--lista canciones)
    (insert "\n  " (propertize "Estudio" 'face 'estudio-titulo) "\n")
    (insert "  " (propertize (file-name-nondirectory (directory-file-name estudio-raiz)) 'face 'shadow)
            (propertize "  ·  música en código con Tidal" 'face 'shadow) "\n\n")
    (insert "  " (propertize "Teclas" 'face 'estudio-seccion) "\n")
    (dolist (k estudio-teclas)
      (insert "    " (propertize (format "%-4s" (car k)) 'face 'estudio-tecla) (cdr k) "\n"))
    (insert "    " (propertize (format "%-4s" (if estudio-evil "SPC" "M-SPC")) 'face 'estudio-tecla)
            (if estudio-evil "el menú (escribiendo, Alt+Espacio)" "el menú (Alt+Espacio)") "\n")
    (insert "\n  " (propertize "Canciones" 'face 'estudio-seccion)
            (propertize "  (su número o un clic para abrirla)" 'face 'shadow) "\n")
    (if (null canciones)
        (insert "    Todavía no hay ninguna: SPC f f (o M-SPC f f) y escribe un nombre acabado en .tidal\n")
      (let ((n 0))
        (dolist (c canciones)
          (setq n (1+ n))
          (insert "    " (propertize (if (<= n 9) (format "%d " n) "  ") 'face 'estudio-tecla))
          (insert-text-button c 'action (lambda (_) (estudio-abrir-cancion c)) 'follow-link t
                              'help-echo "Abrir la canción")
          (insert "\n"))))
    (insert "\n  " (propertize "Estudio" 'face 'estudio-seccion) "\n    ")
    (if (estudio-levantado-p)
        (insert (propertize "● levantado" 'face 'success) ": F5 suena")
      (insert (propertize "○ apagado" 'face 'warning)
              ": para que suene, en otra terminal: nix run .#dev"))
    (insert "\n\n  " (propertize "g actualiza · q cierra esta pantalla · F1 ayuda" 'face 'shadow) "\n")
    (goto-char (point-min))
    (if (> linea 1)
        (progn (forward-line (1- linea)) (move-to-column columna))
      ;; La primera vez, el cursor en la primera canción: Intro la abre.
      (when canciones (search-forward (car canciones) nil t) (goto-char (match-beginning 0))))))

(defun estudio-bienvenida-actualizar ()
  "Vuelve a pintar la bienvenida (las canciones y si el estudio está levantado)."
  (interactive)
  (when (derived-mode-p 'estudio-bienvenida-mode) (estudio--pinta-bienvenida)))

(defun estudio-bienvenida-abrir-n ()
  "Abre la canción con el número de la tecla pulsada."
  (interactive)
  (let* ((n (- last-command-event ?0))
         (c (nth (1- n) estudio--lista)))
    (if c (estudio-abrir-cancion c) (message "No hay canción %d" n))))

(defvar estudio-bienvenida-mode-map
  (let ((m (make-sparse-keymap)))
    (dotimes (i 9) (keymap-set m (number-to-string (1+ i)) #'estudio-bienvenida-abrir-n))
    (keymap-set m "g" #'estudio-bienvenida-actualizar)
    (keymap-set m "q" #'quit-window)
    (keymap-set m "RET" #'push-button)
    m)
  "Las teclas de la bienvenida.")

(define-derived-mode estudio-bienvenida-mode special-mode "Estudio"
  "La pantalla de bienvenida del estudio."
  (setq-local cursor-type nil)
  (setq buffer-read-only t))

(defun estudio-bienvenida ()
  "La pantalla de bienvenida: las teclas, las canciones y si el estudio está levantado."
  (interactive)
  (let ((b (get-buffer-create "*estudio*")))
    (with-current-buffer b
      (unless (derived-mode-p 'estudio-bienvenida-mode) (estudio-bienvenida-mode))
      (estudio--pinta-bienvenida))
    (switch-to-buffer b)
    b))

;; Si el estudio se levanta o se apaga con la bienvenida a la vista, lo dice sin tocar nada.
(unless noninteractive
  (run-with-idle-timer 3 t (lambda ()
                             (let ((b (get-buffer "*estudio*")))
                               (when (and b (get-buffer-window b))
                                 (with-current-buffer b (estudio--pinta-bienvenida)))))))

(defconst estudio-texto-ayuda
  "Ayuda del estudio

Teclas que valen en cualquier sitio
  F5   tocar la canción entera (la guarda antes)
  F6   tocar el bloque del cursor (las líneas entre dos líneas en blanco)
  F8   parar todo
  F1   esta ayuda

Escribir
  Al abrir una canción ya puedes escribir: es como cualquier editor.
  Ctrl+Z deshace. F5 guarda y toca.
  Esc pasa al «modo normal» (el de las teclas de Doom/vim); i vuelve a escribir.
  En la barra de abajo se ve en qué modo estás.

El menú (como en Doom)
  En modo normal:  SPC        Escribiendo:  M-SPC (Alt+Espacio)
  Espera un momento tras pulsarlo y salen todas las opciones.
  SPC SPC  o  SPC .   buscar un fichero del proyecto
  SPC f f             abrir un fichero          SPC f s   guardar
  SPC b b             cambiar de buffer         SPC b k   cerrar el buffer
  SPC i               volver a la bienvenida    SPC h h   esta ayuda
  SPC q q             salir
  SPC m (en una canción):
    p tocar la canción · b tocar el bloque · l mandar la línea
    s parar · t arrancar Tidal

Sin las teclas de vim
  Lanza el editor con ESTUDIO_EVIL=0 nix run .#editor: un Emacs de los de siempre.
  El menú queda en M-SPC; las teclas de función, igual.

Para que suene
  El sonido lo hace SuperDirt: en otra terminal, nix run .#dev (la bienvenida dice si está levantado).
  El Tidal del editor arranca solo al abrir una canción; su salida, en la ventana *tidal*.

Pulsa q para cerrar esta ayuda."
  "El texto de la ayuda (F1).")

(define-derived-mode estudio-ayuda-mode special-mode "Ayuda"
  "La ayuda del estudio.")

(defun estudio-ayuda ()
  "La ayuda del estudio (F1)."
  (interactive)
  (let ((b (get-buffer-create "*ayuda del estudio*")))
    (with-current-buffer b
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert estudio-texto-ayuda)
        (goto-char (point-min))
        (put-text-property (point) (line-end-position) 'face 'estudio-titulo)
        (while (re-search-forward "^[^ \n].*$" nil t)
          (unless (= (match-beginning 0) (point-min))
            (put-text-property (match-beginning 0) (match-end 0) 'face 'estudio-seccion)))
        (goto-char (point-min)))
      (estudio-ayuda-mode))
    (pop-to-buffer b)))

;; Sin fichero en la línea de órdenes, la bienvenida; y abajo, lo primero que hay que saber (en vez del mensaje de
;; Emacs, que sale después de este gancho: de ahí el temporizador). Con initial-buffer-choice, Emacs la enseñaría
;; también cuando se le pasa un fichero, en otra ventana.
(add-hook 'emacs-startup-hook
          (lambda ()
            (unless noninteractive
              (unless (seq-some #'buffer-file-name (buffer-list)) (estudio-bienvenida))
              (run-at-time 0.2 nil #'message "F1 ayuda · F5 toca la canción · F6 el bloque · F8 para"))))

;;; Las teclas.

;; Las de función, en cualquier modo (también escribiendo y sin evil).
(defconst estudio-teclas-funcion
  '(("<f5>" . estudio-tocar-cancion)
    ("<f6>" . estudio-tocar-bloque)
    ("<f8>" . estudio-parar)
    ("<f1>" . estudio-ayuda)))

(defvar estudio-lider "SPC" "El prefijo del menú en modo normal.")
(defvar estudio-lider-escribiendo "M-SPC" "El prefijo del menú escribiendo, o siempre sin evil.")

(when estudio-evil
  ;; Antes de cargar evil: deshacer como Emacs 28+, y C-z libre (por defecto evil la usa para salir de evil).
  (setq evil-undo-system 'undo-redo
        evil-toggle-key "C-M-z"
        evil-want-C-u-scroll nil)
  (when (estudio--requiere 'evil)
    (evil-mode 1)
    ;; Los .tidal se abren escribiendo: quien no sabe vim teclea y ya está.
    (evil-set-initial-state 'tidal-mode 'insert)
    (evil-set-initial-state 'estudio-bienvenida-mode 'motion)
    (evil-set-initial-state 'estudio-ayuda-mode 'motion)
    (keymap-set evil-insert-state-map "C-z" #'undo)
    (evil-define-key* 'motion estudio-bienvenida-mode-map
      "g" #'estudio-bienvenida-actualizar "q" #'quit-window (kbd "RET") #'push-button)
    (dotimes (i 9)
      (evil-define-key* 'motion estudio-bienvenida-mode-map
        (number-to-string (1+ i)) #'estudio-bienvenida-abrir-n))
    (evil-define-key* 'motion estudio-ayuda-mode-map "q" #'quit-window)))
(unless (featurep 'evil) (setq estudio-evil nil estudio-lider estudio-lider-escribiendo))

(defconst estudio-menu
  '(("SPC" project-find-file "buscar fichero del proyecto")
    ("." project-find-file "buscar fichero del proyecto")
    ("i" estudio-bienvenida "bienvenida")
    ("f" nil "ficheros") ("f f" find-file "abrir fichero") ("f s" save-buffer "guardar")
    ("b" nil "buffers") ("b b" switch-to-buffer "cambiar de buffer") ("b k" kill-current-buffer "cerrar buffer")
    ("w" nil "ventanas") ("w w" other-window "otra ventana") ("w d" delete-window "cerrar ventana")
    ("w o" delete-other-windows "solo esta")
    ("h" nil "ayuda") ("h h" estudio-ayuda "ayuda del estudio") ("h k" describe-key "qué hace una tecla")
    ("q" nil "salir") ("q q" save-buffers-kill-terminal "salir"))
  "El menú del líder: (TECLAS ORDEN DESCRIPCIÓN); sin orden, un submenú.")

(defconst estudio-menu-tidal
  '(("p" estudio-tocar-cancion "tocar la canción")
    ("b" estudio-tocar-bloque "tocar el bloque")
    ("l" estudio-tocar-linea "mandar la línea")
    ("s" estudio-parar "parar todo")
    ("t" estudio-arrancar-tidal "arrancar Tidal"))
  "El menú local de los .tidal (SPC m).")

(defun estudio--definiciones (menu)
  "MENU en la forma de `general-define-key': TECLA (ORDEN :which-key DESCRIPCIÓN)."
  (mapcan (lambda (e)
            (list (car e) (if (cadr e)
                              (list (cadr e) :which-key (nth 2 e))
                            (list :ignore t :which-key (nth 2 e)))))
          menu))

(when (estudio--requiere 'general)
  (general-override-mode 1)
  (apply #'general-define-key :keymaps 'override
         (mapcan (lambda (k) (list (car k) (cdr k))) estudio-teclas-funcion))
  (if estudio-evil
      (progn
        (apply #'general-define-key :states '(normal visual motion insert emacs) :keymaps 'override
               :prefix estudio-lider :non-normal-prefix estudio-lider-escribiendo
               (estudio--definiciones estudio-menu))
        (apply #'general-define-key :states '(normal visual motion insert emacs) :keymaps 'tidal-mode-map
               :prefix (concat estudio-lider " m") :non-normal-prefix (concat estudio-lider-escribiendo " m")
               "" '(:ignore t :which-key "canción")
               (estudio--definiciones estudio-menu-tidal)))
    (apply #'general-define-key :keymaps 'override :prefix estudio-lider
           (estudio--definiciones estudio-menu))
    (apply #'general-define-key :keymaps 'tidal-mode-map :prefix (concat estudio-lider " m")
           "" '(:ignore t :which-key "canción")
           (estudio--definiciones estudio-menu-tidal))))
;; Sin general (otro Emacs), al menos las teclas de función.
(unless (featurep 'general)
  (dolist (k estudio-teclas-funcion) (keymap-global-set (car k) (cdr k))))

;;; --comprobar

(defun estudio-comprobar ()
  "Lo que hace «nix run .#editor -- --comprobar»: dice qué ha cargado, qué hace cada tecla y qué verá la bienvenida,
y sale con 1 si algo no ha cargado."
  (let ((bien t))
    (princ (format "editor: tidal-mode %s\n" (if (featurep 'tidal) "cargado" "NO cargado")))
    (unless (featurep 'tidal) (setq bien nil))
    (dolist (p (append '(doom-themes doom-modeline rainbow-delimiters vertico orderless marginalia which-key general)
                       (and estudio-evil '(evil))))
      (princ (format "editor: paquete %s %s\n" p (if (featurep p) "cargado" "NO cargado")))
      (unless (featurep p) (setq bien nil)))
    (dolist (f (reverse estudio-paquetes-fallidos))
      (princ (format "editor: %s no carga: %s\n" (car f) (cdr f))))
    (princ (format "editor: tema %s\n" (mapconcat #'symbol-name custom-enabled-themes " ")))
    (princ (if estudio-evil
               "editor: evil encendido (los .tidal se abren escribiendo; Esc y SPC para el menú)\n"
             "editor: evil apagado (ESTUDIO_EVIL=0)\n"))
    (dolist (k estudio-teclas-funcion)
      (princ (format "editor: %s %s\n" (car k) (key-binding (kbd (car k))))))
    (with-temp-buffer
      (tidal-mode)
      (when estudio-evil (evil-normal-state))
      (dolist (k estudio-menu-tidal)
        (let ((teclas (concat estudio-lider " m " (car k))))
          (princ (format "editor: %s %s\n" teclas (key-binding (kbd teclas)))))))
    (when (memq #'estudio--arrancar-al-abrir tidal-mode-hook)
      (princ "editor: al abrir un .tidal arranca Tidal si no está\n"))
    (dolist (c (estudio-canciones)) (princ (format "editor: bienvenida: %s\n" c)))
    (princ (format "editor: bienvenida: estudio %s\n" (if (estudio-levantado-p) "levantado" "apagado")))
    (dolist (f (reverse estudio-el-cargados)) (princ (format "editor: cargado %s\n" f)))
    (dolist (f (reverse estudio-el-fallidos)) (princ (format "editor: %s no carga: %s\n" (car f) (cdr f))))
    (kill-emacs (if (and bien (null estudio-el-fallidos)) 0 1))))

;;; init.el termina aquí

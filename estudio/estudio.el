;;; estudio.el --- lo común de los dos editores del estudio: Tidal, las teclas de función, las canciones  -*- lexical-binding: t; -*-
;;
;; Lo cargan los dos editores: el de Spacemacs («nix run .#editor», spacemacs.d/) y el sencillo
;; («nix run .#editor-simple», init.el). Aquí no hay aspecto ni menús: lo que hace sonar, lo que para y lo que se ve
;; del proyecto (las canciones y si el estudio está levantado).
;;
;; - F5 toca la canción entera, F6 el bloque del cursor, F8 para, F1 la ayuda: en cualquier modo.
;; - Al abrir un .tidal, Tidal arranca solo (el ghci con tidal del estudio y su BootTidal.hs) si no estaba.
;; - De tidal.el siguen valiendo C-c C-s (arrancar Tidal), C-c C-c (manda UNA línea), C-c C-e (manda el bloque, el
;;   párrafo entero en un solo :{ :}) y C-c C-h (hush).
;; - Carga los .el de las carpetas de ESTUDIO_EL (separadas por «:»; por defecto, herramientas/).

(require 'seq)
(require 'subr-x)
(require 'comint)
(require 'pulse)

;;; Tidal.

;; tidal.el lee estas variables al cargarse (y pregunta la versión del intérprete): van antes del require.
;; -ignore-dot-ghci: el ~/.ghci de quien lo abre no entra en el estudio.
(setq tidal-interpreter (or (getenv "ESTUDIO_GHCI") "ghci")
      tidal-interpreter-arguments '("-ignore-dot-ghci")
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
  "Toca la canción entera desde el principio (F5, SPC m p). Usa `tocar-cancion' de herramientas/ si está cargado.
Apunta la canción en .data/cancion, como .#tocar: la leen el pane del compás y el editor del layout."
  (interactive)
  (estudio--con-cancion
   (estudio--apuntar-cancion)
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

;; La ventana de Tidal, integrada: sin el ruido del arranque de ghci (la versión, la ruta del store, el puerto de
;; control) ni la ristra de «tidal|» que deja cada :{ :}, y con una cabecera que dice qué es.
(defun estudio--filtra-tidal (texto)
  "TEXTO de la salida de Tidal sin el ruido del arranque ni los avisos de continuación de ghci."
  (let ((s texto))
    (setq s (replace-regexp-in-string
             "^\\(GHCi, version .*\\|Installed in .*\\|Listening for external controls.*\\)\n?" "" s))
    (setq s (replace-regexp-in-string "ghci> \\[TidalCycles version \\(.*\\)\\]" "Tidal \\1" s))
    (setq s (replace-regexp-in-string "\\(tidal| \\)+" "" s))
    (setq s (replace-regexp-in-string "\\(tidal> \\)\\{2,\\}" "tidal> " s))
    s))

(defun estudio--ventana-tidal ()
  "En el buffer de Tidal: el filtro de la salida y la cabecera."
  (when (equal (buffer-name) (bound-and-true-p tidal-buffer))
    (add-hook 'comint-preoutput-filter-functions #'estudio--filtra-tidal nil t)
    (setq-local header-line-format
                (list " " (propertize "♪ Tidal" 'face 'bold)
                      (propertize "   F5 toca · F6 el bloque · F8 para · aquí, lo que dice el intérprete" 'face 'shadow)))))
(add-hook 'comint-mode-hook #'estudio--ventana-tidal)

;;; El proyecto: las canciones y el estudio.

(defvar estudio-raiz (file-name-as-directory default-directory)
  "La raíz del proyecto (el editor arranca en ella).")

(defun estudio-canciones ()
  "Los .tidal del proyecto, relativos a la raíz, sin mirar en las carpetas ocultas."
  (sort (mapcar (lambda (f) (file-relative-name f estudio-raiz))
                (directory-files-recursively
                 estudio-raiz "\\.tidal\\'" nil
                 (lambda (d) (not (string-prefix-p "." (file-name-nondirectory d))))))
        #'string<))

(defun estudio-instrumentos ()
  "Las capas de Surge XT del estudio: una lista de (NOMBRE . PATCH), del fichero instrumentos del proyecto (en la
raíz) o, si no tiene, del de estudio/."
  (let ((f (seq-find #'file-exists-p
                     (list (expand-file-name "instrumentos" estudio-raiz)
                           (expand-file-name "estudio/instrumentos" estudio-raiz)))))
    (when f
      (with-temp-buffer
        (insert-file-contents f)
        (let (capas)
          (while (re-search-forward "^capa[ \t]+\\([^ \t\n]+\\)[ \t]+\\(.+?\\)[ \t]*$" nil t)
            (push (cons (match-string 1) (match-string 2)) capas))
          (nreverse capas))))))

;;; La canción que suena: el editor del layout de .#ide la abre sola.
;;
;; .#tocar (y .#grabar, que lo usa) apuntan en .data/cancion la ruta de la canción que mandan; F5, también. El editor
;; del layout (ide.sh le pone ESTUDIO_VIGILA_CANCION) vigila ese fichero y, cuando cambia, abre la canción en su
;; ventana. Sin servidor de Emacs ni socket: no toca el Emacs de nadie. Una ruta que no existe no hace nada.

(require 'filenotify)

(defvar estudio--vigia nil "El vigilante de .data/cancion (file-notify), si lo hay.")

(defun estudio--fichero-cancion ()
  "Dónde se apunta la canción que suena: ESTUDIO_VIGILA_CANCION o, si no, cancion en la carpeta de datos del plato."
  (or (getenv "ESTUDIO_VIGILA_CANCION")
      (expand-file-name "cancion" (or (getenv "ESTUDIO_DATA") (expand-file-name ".data" estudio-raiz)))))

(defun estudio--apuntar-cancion (&optional fichero)
  "Apunta la canción del buffer actual en FICHERO (por defecto, `estudio--fichero-cancion'), si su carpeta existe."
  (let ((f (or fichero (estudio--fichero-cancion))))
    (when (and buffer-file-name (file-directory-p (file-name-directory f)))
      (ignore-errors
        (let ((ruta (file-truename buffer-file-name)))
          (with-temp-file f (insert ruta "\n")))))))

(defun estudio-abrir-la-que-suena (fichero)
  "Abre la canción que dice FICHERO (una ruta por línea, la primera) en la ventana de la canción, si no está ya."
  (let* ((ruta (ignore-errors
                 (string-trim (with-temp-buffer (insert-file-contents fichero) (buffer-string)))))
         (w (or (seq-find (lambda (w) (not (string-prefix-p "*tidal" (buffer-name (window-buffer w)))))
                          (window-list))
                (selected-window))))
    (when (and ruta (not (string-empty-p ruta)) (file-regular-p ruta)
               (not (equal (ignore-errors (file-truename (buffer-file-name (window-buffer w))))
                           (file-truename ruta))))
      (with-selected-window w (switch-to-buffer (find-file-noselect ruta)))
      (unless noninteractive (message "Suena: %s" (file-name-nondirectory ruta))))))

(defun estudio-vigilar-cancion (fichero)
  "Vigila FICHERO (.data/cancion): cada vez que cambia, abre la canción que dice. Vigila su carpeta, que el fichero
puede no existir aún."
  (let ((dir (file-name-directory (expand-file-name fichero)))
        (nombre (file-name-nondirectory fichero)))
    (when estudio--vigia (file-notify-rm-watch estudio--vigia))
    (make-directory dir t)
    (setq estudio--vigia
          (file-notify-add-watch
           dir '(change)
           (lambda (ev)
             (when (and (memq (nth 1 ev) '(created changed renamed))
                        (equal (file-name-nondirectory (or (nth 3 ev) (nth 2 ev))) nombre))
               (estudio-abrir-la-que-suena (expand-file-name nombre dir))))))))

(let ((f (getenv "ESTUDIO_VIGILA_CANCION")))
  (when (and f (not noninteractive))
    (condition-case e (estudio-vigilar-cancion f)
      (error (message "estudio: no puedo vigilar %s: %s" f (error-message-string e))))))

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

(defun estudio-abrir-cancion (fichero)
  "Abre FICHERO (relativo a la raíz)."
  (find-file (expand-file-name fichero estudio-raiz)))

;;; La ayuda (F1). Cada editor pone su texto en `estudio-texto-ayuda'.

(defvar estudio-texto-ayuda "Ayuda del estudio\n\nF5 toca, F6 el bloque, F8 para, F1 esta ayuda."
  "El texto de la ayuda (F1): la primera línea es el título; las que empiezan en la columna 0, secciones.")

(defface estudio-titulo '((t :inherit font-lock-keyword-face :weight bold :height 2.2))
  "El título de la bienvenida y la ayuda.")
(defface estudio-seccion '((t :inherit font-lock-function-name-face :weight bold :height 1.2))
  "Los títulos de sección de la bienvenida y la ayuda.")
(defface estudio-tecla '((t :inherit font-lock-constant-face :weight bold))
  "Una tecla en la bienvenida y la ayuda.")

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

;;; Las teclas.

;; Las de función, en cualquier modo (también escribiendo y sin evil): cada editor las pone en un mapa que gane a
;; todos (`estudio-poner-teclas-de-funcion').
(defconst estudio-teclas-funcion
  '(("<f5>" . estudio-tocar-cancion)
    ("<f6>" . estudio-tocar-bloque)
    ("<f8>" . estudio-parar)
    ("<f1>" . estudio-ayuda)))

(defconst estudio-menu-tidal
  '(("p" estudio-tocar-cancion "tocar la canción")
    ("b" estudio-tocar-bloque "tocar el bloque")
    ("l" estudio-tocar-linea "mandar la línea")
    ("s" estudio-parar "parar todo")
    ("t" estudio-arrancar-tidal "arrancar Tidal"))
  "El menú local de los .tidal (SPC m).")

(defvar estudio-teclas-mode-map
  (let ((m (make-sparse-keymap)))
    (dolist (k estudio-teclas-funcion) (keymap-set m (car k) (cdr k)))
    m)
  "Las teclas de función del estudio.")

(define-minor-mode estudio-teclas-mode
  "Las teclas de función del estudio (F5, F6, F8, F1) en todos los buffers."
  :global t :keymap estudio-teclas-mode-map)

(defun estudio-poner-teclas-de-funcion ()
  "Las teclas de función por encima de cualquier otro mapa (también de los estados de evil)."
  (estudio-teclas-mode 1)
  (add-to-list 'emulation-mode-map-alists `((estudio-teclas-mode . ,estudio-teclas-mode-map))))

;;; --comprobar: lo común a los dos editores.

(defun estudio-comprobar-comun (lider evil)
  "Escribe lo común de --comprobar: las teclas (con LIDER, y en estado normal si EVIL), el arranque de Tidal, la
salida de Tidal, los .el del proyecto. Devuelve nil si algo del proyecto no carga."
  (dolist (k estudio-teclas-funcion)
    (princ (format "editor: %s %s\n" (car k) (key-binding (kbd (car k))))))
  (with-temp-buffer
    (tidal-mode)
    (when evil (evil-normal-state))
    (dolist (k estudio-menu-tidal)
      (let ((teclas (concat lider " m " (car k))))
        (princ (format "editor: %s %s\n" teclas (key-binding (kbd teclas)))))))
  (when (memq #'estudio--arrancar-al-abrir tidal-mode-hook)
    (princ "editor: al abrir un .tidal arranca Tidal si no está\n"))
  (let ((sucio "GHCi, version 9\nghci> [TidalCycles version 1.10.1]\nInstalled in /nix/store/x-tidal\nListening for external controls on 127.0.0.1:6010\ntidal| tidal| tidal> tidal> "))
    ;; El filtro tiene que limpiar y estar puesto en la ventana de Tidal (un comint), no solo existir.
    (when (and (not (string-match-p "Installed in\\|GHCi, version\\|tidal| \\|Listening for"
                                    (estudio--filtra-tidal sucio)))
               (let ((b (get-buffer-create (if (boundp 'tidal-buffer) tidal-buffer "*tidal*"))))
                 (prog1 (with-current-buffer b
                          (comint-mode)
                          (memq #'estudio--filtra-tidal comint-preoutput-filter-functions))
                   (kill-buffer b))))
      (princ "editor: salida de Tidal limpia\n")))
  (dolist (f (reverse estudio-el-cargados)) (princ (format "editor: cargado %s\n" f)))
  (dolist (f (reverse estudio-el-fallidos)) (princ (format "editor: %s no carga: %s\n" (car f) (cdr f))))
  (null estudio-el-fallidos))

(provide 'estudio)
;;; estudio.el termina aquí

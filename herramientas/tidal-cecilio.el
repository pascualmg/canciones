;;; tidal-cecilio.el --- tocar canciones enteras de Tidal desde Emacs  -*- lexical-binding: t; -*-
;; Musica: Pascual. A los mandos: Cecilio.
;; M-x tocar-cancion  (o SPC m p): guarda el .tidal y lo manda entero a Tidal, sentencia a sentencia.
;; M-x parar-cancion  (o SPC m s): silencio (hush).

(require 'tidal)

(defun cecilio--tidal-bloques (texto)
  "Parte TEXTO en sentencias de Tidal y envuelve cada una en :{ :} para ghci."
  (let (bloques actual)
    (dolist (l (split-string texto "\n"))
      (cond
       ((string-match-p "\\`[ \t]*\\'" l) nil)            ; linea en blanco
       ((string-prefix-p "--" l) nil)                      ; comentario
       ((string-match-p "\\`[^ \t]" l)                     ; empieza sentencia nueva
        (when actual (push (nreverse actual) bloques))
        (setq actual (list l)))
       (t (push l actual))))                               ; continuacion
    (when actual (push (nreverse actual) bloques))
    (mapconcat (lambda (b) (concat ":{\n" (string-join b "\n") "\n:}"))
               (nreverse bloques) "\n")))

(defun tocar-cancion ()
  "Manda el .tidal actual entero a Tidal (arranca Tidal si no esta)."
  (interactive)
  (save-buffer)
  (unless (comint-check-proc tidal-buffer) (tidal-start-haskell) (sleep-for 15))
  (tidal-send-string (cecilio--tidal-bloques (buffer-string)))
  ;; Apunta la canción en .data/cancion (ruta absoluta): el editor del layout de .#ide la abre solo
  (let ((raiz (locate-dominating-file buffer-file-name ".data")))
    (when raiz
      (with-temp-file (expand-file-name ".data/cancion" raiz)
        (insert (expand-file-name buffer-file-name) "\n"))))
  (message "Sonando: %s" (file-name-nondirectory buffer-file-name)))

(defun parar-cancion ()
  "Silencio."
  (interactive)
  (tidal-send-string "hush"))

(with-eval-after-load 'tidal
  (when (fboundp 'map!)
    (map! :map tidal-mode-map :localleader
          "p" #'tocar-cancion
          "s" #'parar-cancion)))

(provide 'tidal-cecilio)

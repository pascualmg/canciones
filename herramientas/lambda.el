;;; lambda.el --- engancha el conector de λAMBDA al editor del estudio  -*- lexical-binding: t; -*-
;; El editor del estudio carga los .el de herramientas/ al arrancar (estudio-cargar-el). Este añade
;; herramientas/lambda al load-path y enciende lambda-vivo solo en cualquier .tidal del proyecto: las capas que suenan
;; se iluminan y, en .data/jam-cambio.tidal (lo último que se mandó), cada nota mientras suena.
;; En otro Emacs (el Doom de cada uno): (load "~/src/canciones/herramientas/lambda.el").
;;
;; Además, si ese Emacs no tiene servidor (el editor del directo y el de .#ide no lo tienen), abre uno con nombre
;; propio por pantalla, «lambda» y el número del DISPLAY («lambda1» en la pantalla :1 del directo), para que el agente
;; lo controle con `emacsclient -s lambda1 --eval …' en vez de teclear con xdotool (que escribe dentro del código si
;; el editor está en modo insert: pasó en directo el 22-dic). Nunca pisa un servidor que ya exista con ese nombre.
(add-to-list 'load-path (expand-file-name "lambda" (file-name-directory (or load-file-name buffer-file-name))))
(require 'lambda-vivo)
(require 'server)
(defconst lambda--raiz (expand-file-name ".." (file-name-directory (or load-file-name buffer-file-name)))
  "La raíz del repo de canciones (este fichero está en herramientas/).")
(add-hook 'find-file-hook #'lambda-vivo-auto)

;; Lo que ya estuviera abierto antes de cargar esto (Spacemacs abre la canción antes de su user-config).
(dolist (b (buffer-list))
  (with-current-buffer b (ignore-errors (lambda-vivo-auto))))

(defun lambda--servidor ()
  "Abre el servidor «lambdaN» (N, el número del DISPLAY) si este Emacs no tiene ninguno. Lo apunta en
.data/lambda/editores.log (qué Emacs, con qué nombre y si pudo)."
  (unless noninteractive
    (let* ((nombre (concat "lambda" (replace-regexp-in-string "[^0-9]" "" (or (getenv "DISPLAY") ""))))
           (res (cond ((and (bound-and-true-p server-process) (process-live-p server-process))
                       (format "ya tenía servidor: %s" server-name))
                      ((server-running-p nombre) "ya había otro")
                      (t (setq server-name nombre)
                         (condition-case e (progn (server-start) "abierto")
                           (error (format "error: %s" (error-message-string e)))))))
           (raiz lambda--raiz))
      (when raiz
        (ignore-errors
          (make-directory (expand-file-name ".data/lambda" raiz) t)
          (append-to-file (format "%s pid %d %s: %s\n" (format-time-string "%F %T") (emacs-pid) nombre res) nil
                          (expand-file-name ".data/lambda/editores.log" raiz)))))))
;; Después del arranque entero (Spacemacs abre y cierra cosas mientras carga).
(if after-init-time (lambda--servidor) (add-hook 'emacs-startup-hook #'lambda--servidor))

(provide 'lambda)
;;; lambda.el ends here

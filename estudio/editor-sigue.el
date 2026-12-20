;;; editor-sigue.el --- prueba de checks.editor-sigue: el editor abre solo la canción que suena  -*- lexical-binding: t; -*-
;; Emacs en batch con estudio.el, en un proyecto de mentira (tidal/a.tidal y tidal/b.tidal, .data/). Sin servidor ni
;; socket de nadie: el editor vigila .data/cancion (lo escriben .#tocar, .#grabar y F5).
;;   1. con a.tidal abierta, alguien escribe la ruta de b.tidal en .data/cancion: el editor pasa a b.tidal;
;;   2. una ruta que no existe no lo mueve ni da error;
;;   3. otro fichero de .data/ no lo mueve;
;;   4. F5 (estudio--apuntar-cancion) escribe en .data/cancion la ruta de la canción que toca.
(load (getenv "ESTUDIO_EL"))
(defun mal (fmt &rest args) (princ (concat "editor-sigue: " (apply #'format fmt args) "\n")) (kill-emacs 1))
(defun espera (pred)
  (let ((n 0)) (while (and (not (funcall pred)) (< n 40)) (read-event nil nil 0.1) (setq n (1+ n))) (funcall pred)))
(defun escribe (fichero texto)
  (call-process "sh" nil nil nil "-c" (format "printf '%%s\\n' %s > %s" (shell-quote-argument texto)
                                               (shell-quote-argument fichero))))
(defun abierta ()
  "La canción que se ve: la de la ventana seleccionada (en un editor de verdad, también el buffer actual)."
  (with-current-buffer (window-buffer (selected-window))
    (and buffer-file-name (file-name-nondirectory buffer-file-name))))
(let* ((raiz default-directory)
       (cancion (expand-file-name ".data/cancion" raiz))
       (a (expand-file-name "tidal/a.tidal" raiz))
       (b (expand-file-name "tidal/b.tidal" raiz)))
  (find-file a)
  (estudio-vigilar-cancion cancion)
  (escribe cancion b)
  (unless (espera (lambda () (equal (abierta) "b.tidal")))
    (mal "con .data/cancion apuntando a b.tidal, el editor sigue en %s" (abierta)))
  (princ "editor-sigue: .#tocar escribe b.tidal en .data/cancion y el editor la abre\n")
  (find-file a)
  (escribe cancion (expand-file-name "tidal/no-existe.tidal" raiz))
  (espera (lambda () nil))
  (unless (equal (abierta) "a.tidal") (mal "una canción que no existe lo mueve a %s" (abierta)))
  (escribe (expand-file-name ".data/otra" raiz) b)
  (espera (lambda () nil))
  (unless (equal (abierta) "a.tidal") (mal "otro fichero de .data lo mueve a %s" (abierta)))
  (princ "editor-sigue: ni una canción que no existe ni otro fichero de .data lo mueven\n")
  (find-file b)
  (estudio--apuntar-cancion cancion)
  (let ((dentro (string-trim (with-temp-buffer (insert-file-contents cancion) (buffer-string)))))
    (unless (equal dentro (file-truename b)) (mal "F5 apunta «%s» en .data/cancion" dentro)))
  (princ "editor-sigue: F5 apunta su canción en .data/cancion\n"))
;;; editor-sigue.el ends here

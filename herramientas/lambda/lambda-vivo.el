;;; lambda-vivo.el --- ver una canción de Tidal «ejecutándose» en Emacs  -*- lexical-binding: t; -*-

;; Parte del conector de λAMBDA (herramientas/lambda). Lo que hace Strudel en el navegador, pero en Emacs:
;; cada medio segundo lee el compás que suena (.data/compas, lo escribe el Tidal del estudio) y
;;   - ilumina las capas (líneas dN / p "x") que suenan en ese compás, según sus máscaras «mask "<t!8 f!16 …>"»;
;;   - apaga las que están calladas en ese compás;
;;   - pone arriba el compás, la sección y una barra de progreso.
;; Uso: M-x lambda-vivo en el buffer de la canción; otra vez para quitarlo.

(defvar lambda-vivo-raiz nil "Raíz del repo de canciones (donde está .data/compas).")
(defvar-local lambda-vivo--timer nil)
(defvar-local lambda-vivo--ovs nil)
(defvar-local lambda-vivo--pulso nil "Alterna en cada vuelta del temporizador: el latido.")

(defface lambda-vivo-suena (quote ((t :background "#14532d" :foreground "#e8ffe8" :weight bold :extend t))) "Capa que suena en este compás.")
(defface lambda-vivo-calla (quote ((t :foreground "#4a4a4a" :slant italic))) "Capa callada en este compás.")
(defface lambda-vivo-nota (quote ((t :background "#f59e0b" :foreground "black" :weight bold))) "La nota que suena ahora (como en Strudel).")
(defvar-local lambda-vivo--notas-ovs nil)
(defvar-local lambda-vivo--brillo (make-hash-table :test (quote equal))
  "Posición de nota → última vez que sonó (float-time), para la estela.")
(defvar lambda-vivo-estela 0.25 "Segundos que una nota sigue marcada (subrayada) después de sonar.")
(defvar lambda-vivo-colores
  '("#f59e0b" "#22d3ee" "#a3e635" "#f472b6" "#c084fc" "#fb7185" "#facc15" "#34d399")
  "Un color por capa (d1, d2…, por turno), para distinguir qué capa toca cada nota.")

(defun lambda-vivo--color-capa (inicio)
  "Color de la capa cuya línea empieza por INICIO (\"d3 $ …\" → el tercero)."
  (let ((n (if (string-match "\\`d\\([0-9]+\\)" inicio) (string-to-number (match-string 1 inicio))
             (abs (sxhash inicio)))))
    (nth (mod (max 0 (1- n)) (length lambda-vivo-colores)) lambda-vivo-colores)))
(defvar-local lambda-vivo--timer-notas nil)

(defun lambda-vivo--notas (buf)
  "Ilumina las notas que suenan ahora, según .data/lambda/sonando (lo escribe el hilo de vivo.ghci)."
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (condition-case err
          (let ((f (expand-file-name ".data/lambda/sonando" lambda-vivo-raiz)))
            (mapc (function delete-overlay) lambda-vivo--notas-ovs) (setq lambda-vivo--notas-ovs nil)
            (when (and (file-exists-p f) buffer-file-name
                       (string-suffix-p ".data/jam-cambio.tidal" buffer-file-name))
              (let ((ahora (float-time)))
                ;; Lo que suena ahora se apunta con su hora; lo que acaba de sonar se queda un rato con estela.
                (dolist (l (split-string (with-temp-buffer (insert-file-contents f) (buffer-string)) "\n" t))
                  (let ((v (mapcar (function string-to-number) (split-string l " " t))))
                    (when (= (length v) 4) (puthash v ahora lambda-vivo--brillo))))
                (maphash
                 (lambda (v visto)
                   (let ((edad (- ahora visto)))
                     (if (> edad lambda-vivo-estela) (remhash v lambda-vivo--brillo)
                       (save-excursion
                         (goto-char (point-min))
                         (when (zerop (forward-line (1- (nth 1 v))))
                           (let* ((lb (line-beginning-position)) (le (line-end-position))
                                  (a (min le (+ lb (1- (nth 0 v))))) (b (min le (+ lb (1- (nth 2 v))))))
                             (when (< a b)
                               (let ((ov (make-overlay a b))
                                     (color (lambda-vivo--color-capa (buffer-substring lb (min le (+ lb 12))))))
                                 (overlay-put ov (quote face)
                                              (if (< edad 0.01)
                                                  (list :background color :foreground "black" :weight 'bold)
                                                (list :foreground color :weight 'bold :underline color)))
                                 (overlay-put ov (quote priority) 100)
                                 (push ov lambda-vivo--notas-ovs)))))))))
                 lambda-vivo--brillo))))
        (error (message "lambda-vivo notas: %S" err))))))

(defun lambda-vivo--mascara (txt)
  "Lista de booleanos de la máscara TXT (\"t!8 f!16 t\")."
  (let (r)
    (dolist (tok (split-string txt " " t) (nreverse r))
      (let* ((p (split-string tok "!")) (v (member (car p) '("t" "1")))
             (n (if (cadr p) (string-to-number (cadr p)) 1)))
        (dotimes (_ n) (push (and v t) r))))))

(defun lambda-vivo--activa-p (linea compas)
  "¿Suena en COMPAS la capa de LINEA? Sin máscaras, siempre."
  (let ((pos 0) masks)
    (while (string-match "mask \"<\\([^>]*\\)>\"" linea pos)
      (let ((m (match-string 1 linea)))
        (setq pos (match-end 0))
        (push (lambda-vivo--mascara m) masks)))
    (or (null masks)
        (seq-some (lambda (m) (and m (nth (mod compas (length m)) m))) masks))))

(defun lambda-vivo--total ()
  "Compases de la canción: la longitud de la primera máscara."
  (save-excursion
    (goto-char (point-min))
    (if (re-search-forward "mask \"<\\([^>]*\\)>\"" nil t)
        (length (lambda-vivo--mascara (match-string 1))) 0)))

(defun lambda-vivo--seccion (compas)
  "Nombre de la sección según la línea «-- Intro 16 · A 16 · …» de la cabecera."
  (save-excursion
    (goto-char (point-min))
    (when (re-search-forward "^-- \\([^ \n]+ [0-9]+ · .*[0-9]\\)\\.?$" nil t)
      (let ((acc 0) res)
        (dolist (s (split-string (match-string 1) " · ") res)
          (when (string-match "\\(.*\\) \\([0-9]+\\)$" s)
            (let ((n (string-to-number (match-string 2 s))))
              (when (and (not res) (< compas (+ acc n))) (setq res (match-string 1 s)))
              (setq acc (+ acc n)))))))))

(defun lambda-vivo--pinta (buf)
  (condition-case err (lambda-vivo--pinta-1 buf)
    (error (message "lambda-vivo: %S" err))))

(defun lambda-vivo--pinta-1 (buf)
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (let* ((f (expand-file-name ".data/compas" lambda-vivo-raiz))
             (c (and (file-exists-p f)
                     (floor (string-to-number (with-temp-buffer (insert-file-contents f) (buffer-string))))))
             (total (lambda-vivo--total)))
        (when c
          (let ((k (if (> total 0) (mod c total) c)))
            (mapc (function delete-overlay) lambda-vivo--ovs) (setq lambda-vivo--ovs nil lambda-vivo--pulso (not lambda-vivo--pulso))
            (save-excursion
              (goto-char (point-min))
              (while (re-search-forward "^\\(d[0-9]+\\|p \"[^\"]+\"\\) \\$" nil t)
                (let* ((ini (line-beginning-position)) (fin (line-end-position))
                       (ov (make-overlay ini (1+ fin))))
                  (let ((on (lambda-vivo--activa-p (buffer-substring ini fin) k)))
                    (overlay-put ov (quote face) (if on (quote lambda-vivo-suena) (quote lambda-vivo-calla)))
                    (overlay-put ov (quote before-string)
                                 (if on (propertize (if lambda-vivo--pulso "▶▶ " "▷▷ ") (quote face) (quote lambda-vivo-suena)) "   ")))
                  (push ov lambda-vivo--ovs))))
            (let* ((ancho 40) (lleno (if (> total 0) (/ (* ancho k) total) 0)))
              (setq header-line-format
                    (if (> total 0)
                        (format " ▶ compás %d/%d · %s  [%s%s]" (1+ k) total (or (lambda-vivo--seccion k) "")
                                (make-string lleno ?█) (make-string (- ancho lleno) ?·))
                      (format " ▶ compás %d · en bucle" (1+ k)))))))))))

(defun lambda-vivo-auto ()
  "Enciende lambda-vivo en los .tidal de un proyecto con .data/ (para find-file-hook)."
  (when (and buffer-file-name (string-suffix-p ".tidal" buffer-file-name) (not lambda-vivo--timer))
    (let ((raiz (locate-dominating-file buffer-file-name ".data")))
      (when raiz
        ;; El cambio de la jam se lee de arriba: la cabecera con el subtítulo y las capas.
        (when (string-suffix-p ".data/jam-cambio.tidal" buffer-file-name) (goto-char (point-min)))
        (lambda-vivo raiz)))))

(defun lambda-vivo (&optional raiz)
  "Activa o quita la vista en vivo de la canción del buffer actual."
  (interactive)
  (setq lambda-vivo-raiz (file-name-as-directory
                         (expand-file-name (or raiz lambda-vivo-raiz (locate-dominating-file default-directory ".data")))))
  (if lambda-vivo--timer
      (progn (cancel-timer lambda-vivo--timer) (setq lambda-vivo--timer nil)
             (when lambda-vivo--timer-notas (cancel-timer lambda-vivo--timer-notas) (setq lambda-vivo--timer-notas nil))
             (mapc (function delete-overlay) lambda-vivo--notas-ovs) (setq lambda-vivo--notas-ovs nil)
             (mapc #'delete-overlay lambda-vivo--ovs) (setq lambda-vivo--ovs nil header-line-format nil))
    (let ((buf (current-buffer)))
      (setq lambda-vivo--timer (run-with-timer 0 0.5 (lambda () (lambda-vivo--pinta buf)))
            lambda-vivo--timer-notas (run-with-timer 0 0.05 (lambda () (lambda-vivo--notas buf)))))))

(provide 'lambda-vivo)
;;; lambda-vivo.el ends here

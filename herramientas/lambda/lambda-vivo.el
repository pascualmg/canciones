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

(defface lambda-vivo-suena '((t :background "#1d3b2a" :extend t)) "Capa que suena en este compás.")
(defface lambda-vivo-calla '((t :foreground "#555555")) "Capa callada en este compás.")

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
            (mapc #'delete-overlay lambda-vivo--ovs) (setq lambda-vivo--ovs nil)
            (save-excursion
              (goto-char (point-min))
              (while (re-search-forward "^\\(d[0-9]+\\|p \"[^\"]+\"\\) \\$" nil t)
                (let* ((ini (line-beginning-position)) (fin (line-end-position))
                       (ov (make-overlay ini (1+ fin))))
                  (overlay-put ov 'face (if (lambda-vivo--activa-p (buffer-substring ini fin) k)
                                            'lambda-vivo-suena 'lambda-vivo-calla))
                  (push ov lambda-vivo--ovs))))
            (let* ((ancho 40) (lleno (if (> total 0) (/ (* ancho k) total) 0)))
              (setq header-line-format
                    (if (> total 0)
                        (format " ▶ compás %d/%d · %s  [%s%s]" (1+ k) total (or (lambda-vivo--seccion k) "")
                                (make-string lleno ?█) (make-string (- ancho lleno) ?·))
                      (format " ▶ compás %d · en bucle" (1+ k)))))))))))

(defun lambda-vivo (&optional raiz)
  "Activa o quita la vista en vivo de la canción del buffer actual."
  (interactive)
  (setq lambda-vivo-raiz (or raiz lambda-vivo-raiz (locate-dominating-file default-directory ".data")))
  (if lambda-vivo--timer
      (progn (cancel-timer lambda-vivo--timer) (setq lambda-vivo--timer nil)
             (mapc #'delete-overlay lambda-vivo--ovs) (setq lambda-vivo--ovs nil header-line-format nil))
    (let ((buf (current-buffer)))
      (setq lambda-vivo--timer (run-with-timer 0 0.5 (lambda () (lambda-vivo--pinta buf)))))))

(provide 'lambda-vivo)
;;; lambda-vivo.el ends here

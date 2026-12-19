;;; init.el --- el editor del estudio: un Emacs pequeño con tidal-mode  -*- lexical-binding: t; -*-
;;
;; Lo lanza «nix run .#editor». No lee la configuración de nadie (-q): solo esto y los .el del proyecto. Es del
;; proyecto: cámbialo a tu gusto.
;;
;; - Los .tidal se abren en tidal-mode. C-c C-s arranca Tidal (el ghci con tidal del estudio y su BootTidal.hs);
;;   C-c C-c manda la línea o el bloque, C-c C-e el bloque, C-c C-h para todo (hush).
;; - SuperDirt va aparte: «nix run .#dev» lo levanta en su panel.
;; - Carga los .el de las carpetas de ESTUDIO_EL (separadas por «:»; por defecto, herramientas/).

(setq inhibit-startup-screen t
      make-backup-files nil
      auto-save-default nil)

;; tidal.el lee estas variables al cargarse (y pregunta la versión del intérprete): van antes del require.
(setq tidal-interpreter (or (getenv "ESTUDIO_GHCI") "ghci")
      tidal-boot-script-path (getenv "ESTUDIO_BOOT"))
(require 'tidal)
(add-to-list 'auto-mode-alist '("\\.tidal\\'" . tidal-mode))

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

(defun estudio-comprobar ()
  "Lo que hace «nix run .#editor -- --comprobar»: dice qué ha cargado y sale con 1 si algo no ha cargado."
  (princ (format "editor: tidal-mode %s\n" (if (featurep 'tidal) "cargado" "NO cargado")))
  (dolist (f (reverse estudio-el-cargados)) (princ (format "editor: cargado %s\n" f)))
  (dolist (f (reverse estudio-el-fallidos)) (princ (format "editor: %s no carga: %s\n" (car f) (cdr f))))
  (kill-emacs (if (and (featurep 'tidal) (null estudio-el-fallidos)) 0 1)))

;;; init.el termina aquí

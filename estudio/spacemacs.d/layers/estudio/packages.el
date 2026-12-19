;;; packages.el --- la capa del estudio: tidal con los atajos del estudio  -*- lexical-binding: t; -*-
;;
;; Hay una capa oficial, tidalcycles, pero usa SPC m s y SPC m t como prefijos (silence, tidal): aquí son «parar» y
;; «arrancar Tidal». Por eso la capa es propia y es la dueña del paquete tidal.

(defconst estudio-packages '(tidal))

(defun estudio/init-tidal ()
  (use-package tidal
    :defer t
    :init
    (spacemacs/declare-prefix-for-mode 'tidal-mode "m" "canción")
    (spacemacs/set-leader-keys-for-major-mode 'tidal-mode
      "p" 'estudio-tocar-cancion
      "b" 'estudio-tocar-bloque
      "l" 'estudio-tocar-linea
      "s" 'estudio-parar
      "t" 'estudio-arrancar-tidal)))

;;; packages.el termina aquí

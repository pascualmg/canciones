;;; lambda.el --- engancha el conector de λAMBDA al editor del estudio  -*- lexical-binding: t; -*-
;; El editor del estudio carga los .el de herramientas/ al arrancar (estudio-cargar-el). Este añade
;; herramientas/lambda al load-path y enciende lambda-vivo solo en cualquier .tidal del proyecto: las capas que suenan
;; se iluminan y, en .data/jam-cambio.tidal (lo último que se mandó), cada nota mientras suena.
;; En otro Emacs (el Doom de cada uno): (load "~/src/canciones/herramientas/lambda.el").
(add-to-list 'load-path (expand-file-name "lambda" (file-name-directory (or load-file-name buffer-file-name))))
(require 'lambda-vivo)
(add-hook 'find-file-hook #'lambda-vivo-auto)
(provide 'lambda)
;;; lambda.el ends here

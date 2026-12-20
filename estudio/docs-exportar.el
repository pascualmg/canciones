;;; docs-exportar.el --- La documentación (docs/estudio.org) a HTML, en batch y sin la configuración de nadie. -*- lexical-binding: t -*-
;; La lanza el flake (docsHtml) con «emacs -Q --batch -l docs-exportar.el» en una copia de docs/ donde ya están los
;; SVG de los diagramas. Un enlace roto para la exportación (org-export-with-broken-links nil): no sale un HTML a medias.
;; Sin fecha, autor ni validador: el mismo HTML en cada máquina.
(require 'ox-html)
(setq org-export-with-broken-links nil
      org-export-with-author nil
      org-export-time-stamp-file nil
      org-html-validation-link nil
      org-html-postamble nil
      org-html-inline-images t
      org-html-htmlize-output-type nil
      org-html-doctype "html5"
      org-html-html5-fancy t
      org-html-head-include-scripts nil
      make-backup-files nil
      org-html-head
      "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
<style>
body { max-width: 52rem; margin: 2rem auto; padding: 0 1rem; font-family: sans-serif; line-height: 1.5; color: #222; }
h1, h2, h3 { line-height: 1.2; } h2 { border-bottom: 1px solid #ddd; padding-bottom: .2rem; margin-top: 2.5rem; }
code { background: #f3f3f3; padding: 0 .2rem; border-radius: 3px; }
table { border-collapse: collapse; margin: 1rem 0; } td, th { border: 1px solid #ccc; padding: .3rem .5rem; vertical-align: top; }
img { max-width: 100%; height: auto; display: block; margin: 1rem auto; }
#table-of-contents { background: #faf8f3; padding: .5rem 1rem; border-radius: 6px; }
</style>")
(with-current-buffer (find-file-noselect "estudio.org")
  (org-export-to-file 'html "index.html"))
;;; docs-exportar.el ends here

#!/usr/bin/env bash
# docs.sh [--servir [PUERTO] | --sin-abrir]: la documentación del estudio en HTML. Es «nix run .#docs».
#
# El HTML lo genera el flake (docsHtml: los diagramas de docs/diagramas/*.dot a SVG con Graphviz y docs/estudio.org a
# HTML con un Emacs en batch, sin la configuración de nadie); aquí solo se copia a .data/docs/ y se abre:
#
#   docs               lo abre en el navegador (xdg-open)
#   docs --servir [P]  lo sirve en http://127.0.0.1:P/ (8077 por defecto), solo en local, hasta Ctrl+C
#   docs --sin-abrir   solo lo copia y dice dónde está
#
# Nix pone ESTUDIO_DOCS_HTML (la carpeta del HTML) y el PATH (xdg-open, darkhttpd).
set -euo pipefail
: "${ESTUDIO_DOCS_HTML:?lo pone Nix}"
modo=abrir puerto=8077
case "${1:-}" in
  --servir) modo=servir; [ -z "${2:-}" ] || puerto=$2 ;;
  --sin-abrir) modo=nada ;;
  "") ;;
  *) echo "uso: nix run .#docs [-- --servir [PUERTO] | --sin-abrir]" >&2; exit 2 ;;
esac
case $puerto in ''|*[!0-9]*) echo "docs: el puerto tiene que ser un número" >&2; exit 2 ;; esac
dir=${ESTUDIO_DATA:-.data}/docs
rm -rf "$dir"; mkdir -p "$dir"
cp -rL "$ESTUDIO_DOCS_HTML"/. "$dir"/; chmod -R u+w "$dir"
echo "docs: $dir/index.html" >&2
case $modo in
  abrir) exec xdg-open "$dir/index.html" ;;
  servir) echo "docs: en http://127.0.0.1:$puerto/ (Ctrl+C para parar)" >&2
          exec darkhttpd "$dir" --addr 127.0.0.1 --port "$puerto" --no-listing ;;
  nada) ;;
esac

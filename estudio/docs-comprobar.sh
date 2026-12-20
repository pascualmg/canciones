#!/usr/bin/env bash
# docs-comprobar.sh DOCS APP...: la documentación (DOCS/estudio.org) está al día con el flake. Lo lanza checks.docs con
# la lista de las apps del flake (builtins.attrNames), así que la lista sale de una sola fuente: el flake.
#
#   - cada app tiene su entrada en la referencia («** =nix run .#APP=»), y no hay entrada de una app que no existe;
#   - cada enlace interno ([[#ID]]) va a una sección con ese CUSTOM_ID;
#   - cada fichero enlazado ([[file:X]]) existe; un diagrama X.svg, por su fuente X.dot (el SVG lo genera el flake).
# Sale con 0 si todo está bien y con 1 si algo no (dice qué).
set -euo pipefail
[ $# -ge 1 ] || { echo "uso: docs-comprobar.sh DOCS APP..." >&2; exit 2; }
docs=$1; shift
org=$docs/estudio.org
[ -f "$org" ] || { echo "docs: no existe $org" >&2; exit 1; }
rc=0
mal() { echo "docs: $*" >&2; rc=1; }

documentadas=$(grep -oE '^\*\* =nix run \.#[a-z0-9-]+=' "$org" | sed 's/.*#//; s/=$//' | sort -u)
for app in "$@"; do
  grep -qxF -- "$app" <<< "$documentadas" || mal "la app «$app» del flake no está en la referencia (** =nix run .#$app=)"
done
flake=$(printf '%s\n' "$@" | sort -u)
while read -r app; do
  [ -n "$app" ] || continue
  grep -qxF -- "$app" <<< "$flake" || mal "la referencia habla de «.#$app», que el flake no tiene"
done <<< "$documentadas"

ids=$(grep -oE '^:CUSTOM_ID: +[^ ]+' "$org" | awk '{print $2}' | sort)
[ -z "$(uniq -d <<< "$ids")" ] || mal "CUSTOM_ID repetido: $(uniq -d <<< "$ids" | tr '\n' ' ')"
while read -r id; do
  [ -n "$id" ] || continue
  grep -qxF -- "$id" <<< "$ids" || mal "el enlace [[#$id]] no va a ninguna sección"
done <<< "$(grep -oE '\[\[#[^]]+\]' "$org" | sed 's/^\[\[#//; s/\]$//' | sort -u)"

while read -r f; do
  [ -n "$f" ] || continue
  case $f in
    *.svg) [ -f "$docs/${f%.svg}.dot" ] || mal "el diagrama $f no tiene su fuente ${f%.svg}.dot" ;;
    *) [ -e "$docs/$f" ] || mal "el enlace [[file:$f]] va a un fichero que no existe" ;;
  esac
done <<< "$(grep -oE '\[\[file:[^]]+\]' "$org" | sed 's/^\[\[file://; s/\]$//' | sort -u)"

[ $rc -eq 0 ] && echo "docs: las $# apps del flake, en la referencia; los enlaces internos y los diagramas, en su sitio"
exit $rc

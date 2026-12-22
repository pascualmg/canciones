#!/usr/bin/env bash
# editor-directo.sh: pone en la pantalla del directo (.#directo) el editor de λAMBDA en vez del del estudio.
# El de .#directo (Spacemacs) no enseñaba lambda-vivo ni tiene servidor, y el agente no podía manejarlo más que tecleando
# con xdotool (22-dic: el texto acabó escrito dentro del código, en directo). Este es un Emacs limpio con:
#   - .data/jam-cambio.tidal abierto, arriba, recargándose solo y con lambda-vivo (cada nota, su color y su estela)
#   - haskell-mode para los colores del código (del Emacs del flake), sin Tidal propio ni nada que pregunte
#   - servidor «lambda1» (o lambda + número de la pantalla): emacsclient -s lambda1 --eval …
# Uso (lo llama «lambda editor-directo»): con el directo abierto. Mata el editor del estudio por PID, solo ese.
set -uo pipefail
raiz=$(git -C "$(dirname "$(readlink -f "$0")")" rev-parse --show-toplevel); cd "$raiz" || exit 1
pantalla=${LAMBDA_PANTALLA:-:1} letra=${LAMBDA_LETRA:-175} ancho=${LAMBDA_ANCHO:-1280} alto=${LAMBDA_ALTO:-1080}
nombre="lambda${pantalla//[^0-9]/}"
# El editor del estudio en el directo: su ESTUDIO_DATOS acaba en directo/editor.
for p in $( { pgrep -x emacs; pgrep -f "emacs-31.*-q -l .*directo/editor"; } | sort -u); do
  tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -q '^ESTUDIO_DATOS=.*directo/editor$' && kill "$p" && echo "editor del estudio ($p) fuera"
done
emacsclient -s "$nombre" --eval '(kill-emacs)' >/dev/null 2>&1 || true
emacs_bin=$(nix eval --raw .#apps.x86_64-linux.editor.program 2>/dev/null | xargs -r grep -oE '/nix/store/[^ ]*emacs-with-packages[^/]*/bin/emacs' | head -1)
emacs_bin=${emacs_bin:-emacs}
DISPLAY=$pantalla setsid nohup "$emacs_bin" -Q --eval "(progn
  (load-theme 'modus-vivendi t) (set-face-attribute 'default nil :height $letra)
  (menu-bar-mode -1) (tool-bar-mode -1) (scroll-bar-mode -1) (blink-cursor-mode -1)
  (setq inhibit-startup-screen t debug-on-error nil auto-revert-interval 0.5 revert-without-query '(\".\")
        auto-revert-verbose nil)
  (global-auto-revert-mode 1) (global-display-line-numbers-mode 1)
  (when (require 'haskell-mode nil t) (add-to-list 'auto-mode-alist '(\"\\\\.tidal\\\\'\" . haskell-mode)))
  (setq haskell-mode-hook nil)
  (setq server-name \"$nombre\") (server-start)
  (load \"$raiz/herramientas/lambda.el\")
  (find-file \"$raiz/.data/jam-cambio.tidal\") (goto-char (point-min)))" </dev/null >"$raiz/.data/lambda/editor-directo.log" 2>&1 &
pid=$!
for i in $(seq 1 20); do w=$(DISPLAY=$pantalla xdotool search --pid "$pid" 2>/dev/null | tail -1); [ -n "$w" ] && break; sleep 0.5; done
[ -n "${w:-}" ] && DISPLAY=$pantalla xdotool windowmove "$w" 0 0 windowsize "$w" "$ancho" "$alto"
for i in $(seq 1 20); do emacsclient -s "$nombre" --eval t >/dev/null 2>&1 && break; sleep 0.5; done
emacsclient -s "$nombre" --eval '(with-current-buffer "jam-cambio.tidal" (list (buffer-name) (and lambda-vivo--timer t)))'
echo "editor del directo: pid $pid, servidor $nombre"

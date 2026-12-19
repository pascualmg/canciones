export DISPLAY=:0
P=$(xdotool getactivewindow)
W=$(xdotool search --name "Strudel REPL - Google Chrome" | tail -1); [ -z "$W" ] && { echo NO-STRUDEL; exit 1; }
xclip -selection clipboard -i /tmp/strudel-actual.js
xdotool windowactivate --sync $W; xdotool mousemove "${X:-290}" "${Y:-1890}" click 1; sleep .2
xdotool key --window $W ctrl+a ctrl+v; sleep .3; xdotool key --window $W ctrl+Return; sleep .2
[ -n "$P" ] && xdotool windowactivate $P
sleep 5; scrot -o /tmp/s7.png

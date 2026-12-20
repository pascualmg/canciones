# cabecera.awk CANCIÓN.tidal: lo que dice la cabecera de una canción (los comentarios del principio), en líneas:
#
#   total N             los compases de la canción («-- 72 compases …»; si no lo dice, el final de la última sección)
#   bpm X               el tempo («setcps (140/60/4)» o «140 BPM» en la cabecera); nada si no lo dice
#   seccion A B NOMBRE  cada sección («--   16-23   ARRIBA (estribillo): …»: del compás A al B, los dos dentro; el
#                       nombre, hasta los dos puntos)
#
# Lo usan el pane del compás de «nix run .#ide» y «nix run .#grabar» (que para tras el último compás).
function num(s) { return s + 0 }
# La cabecera acaba en la primera línea que no es un comentario (ni está vacía): las secciones, solo en ella.
!/^[ \t]*(--|$)/ { cuerpo = 1 }
!cuerpo && /^--[ \t]*[0-9]+[ \t]+compases/ && !total {
  s = $0; sub(/^--[ \t]*/, "", s); total = num(s)
}
!cuerpo && /^--[ \t]+[0-9]+-[0-9]+[ \t]+[^ \t]/ {
  s = $0; sub(/^--[ \t]+/, "", s)
  split(s, r, /[ \t]+/); split(r[1], ab, "-")
  nombre = s; sub(/^[0-9]+-[0-9]+[ \t]+/, "", nombre); sub(/:.*$/, "", nombre); sub(/[ \t]+$/, "", nombre)
  secciones[++n] = num(ab[1]) " " num(ab[2]) " " nombre
  if (num(ab[2]) + 1 > fin) fin = num(ab[2]) + 1
}
!cuerpo && !bpm && /^--.*[0-9]+([.,][0-9]+)?[ \t]*BPM/ {
  s = $0; sub(/[ \t]*BPM.*$/, "", s); sub(/^.*[^0-9.,]/, "", s); sub(/,/, ".", s); bpm = s
}
/^[ \t]*setcps[ \t]*\(?[ \t]*[0-9.]+[ \t]*\/[ \t]*60[ \t]*\/[ \t]*4/ {
  s = $0; sub(/^[ \t]*setcps[ \t]*\(?[ \t]*/, "", s); sub(/[ \t]*\/.*$/, "", s); bpm = s
}
END {
  if (!total) total = fin
  if (total) print "total " total
  if (bpm != "") print "bpm " bpm
  for (i = 1; i <= n; i++) print "seccion " secciones[i]
}

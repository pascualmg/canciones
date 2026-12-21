# subtitulo.awk: el subtítulo del directo, sacado de la cabecera de un cambio (.data/jam-cambio.tidal).
#
# La cabecera, arriba del fichero: una línea «-- ═══ TÍTULO ═══», la explicación en comentarios «--» y una línea «--»
# sola que la cierra. Saca el título (sin los ═══) y la explicación, sin los «--». Las líneas «--» vacías de antes de
# la explicación no cuentan; la primera de después, cierra. Cualquier línea que no sea un comentario, también. Sin
# cabecera, no saca nada (y en el directo no sale subtítulo).
!empezado {
  if ($0 ~ /^--[ \t]*═══/) {
    titulo = $0
    sub(/^--[ \t]*(═)+[ \t]*/, "", titulo); sub(/[ \t]*(═)+[ \t]*$/, "", titulo)
    print titulo
    empezado = 1
  }
  next
}
!/^--/ { exit }
{
  linea = $0
  sub(/^--[ \t]?/, "", linea); sub(/[ \t]+$/, "", linea)
  if (linea == "") { if (texto) exit; next }
  print linea
  texto = 1
}

# trocear.awk: parte una canción de Tidal en sentencias para ghci, cada una en su :{ :}.
# Una sentencia empieza en la columna 0 (d1, let, hush, setcps…) y sigue en las líneas sangradas de debajo.
# Las líneas en blanco y los comentarios de la columna 0 no se mandan. Varias sentencias en un solo :{ :} dan un
# error de tipos en ghci: por eso cada una va en el suyo.
# Con -v marcas=1, antes de cada sentencia sale «putStrLn "@@linea N"» (N, la línea donde empieza): la usa
# comprobar.sh para decir en qué línea está un error.
function suelta() {
  if (buf != "") {
    if (marcas) printf "putStrLn \"@@linea %d\"\n", inicio
    printf ":{\n%s:}\n", buf
    buf = ""
  }
}
/^[[:space:]]*$/ { next }
/^--/ { next }
/^[^ \t]/ { suelta(); inicio = NR }
{ buf = buf $0 "\n" }
END { suelta() }

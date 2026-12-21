#!/usr/bin/env perl
# Envuelve cada cadena de mini-notación de un .tidal en (deltaContext COL LINEA "…") para que Tidal sepa en qué línea y
# columna DEL FICHERO está cada nota. Así lambda-vivo.el puede iluminar la nota exacta que suena (como Strudel).
# No toca: comentarios, el nombre de «p "capa"» ni las cadenas dentro de listas (calla ["bajo"], soloEstas ["6"]).
use strict; use warnings; use utf8;
binmode STDIN, ':utf8'; binmode STDOUT, ':utf8';
my $n = 0;
while (my $l = <STDIN>) {
  $n++;
  if ($l =~ /^\s*--/) { print $l; next; }
  my ($out, $i, $len) = ('', 0, length $l);
  while ($i < $len) {
    my $c = substr($l, $i, 1);
    if ($c eq '-' && substr($l, $i, 2) eq '--') { $out .= substr($l, $i); last; }
    if ($c ne '"') { $out .= $c; $i++; next; }
    my $fin = index($l, '"', $i + 1);
    if ($fin < 0) { $out .= substr($l, $i); last; }
    my $cad = substr($l, $i, $fin - $i + 1);
    (my $antes = substr($l, 0, $i)) =~ s/\s+$//;
    if ($antes =~ /[\[,]$/ || $antes =~ /(^|[^\w'])p$/) { $out .= $cad; }
    else { $out .= sprintf('(deltaContext %d %d %s)', $i + 1, $n - 1, $cad); }
    $i = $fin + 1;
  }
  print $out;
}

// probar-strudel.mjs: evalúa una canción de Strudel sin navegador y cuenta los eventos de cada compás.
// Sirve para pillar errores (una capa que no evalúa, una máscara que no corta) antes de enlazarla en un post.
// No comprueba que los sonidos existan en strudel.cc, solo el código.
// Instalar una vez, en una carpeta aparte:
//   mkdir -p /tmp/strudel-test && cd /tmp/strudel-test && echo '{"type":"module"}' > package.json
//   nix shell nixpkgs#nodejs -c npm install @strudel/core @strudel/mini @strudel/tonal @strudel/transpiler
// Usar (desde esa carpeta, con el guion copiado allí): node probar-strudel.mjs ~/src/canciones/strudel/X.js 128
import * as core from '@strudel/core';
import * as mini from '@strudel/mini';
import * as tonal from '@strudel/tonal';
import { transpiler } from '@strudel/transpiler';
import { readFileSync } from 'fs';
const { evalScope, evaluate, Pattern } = core;
await evalScope(core, mini, tonal);
const pats = [];
Pattern.prototype.p = function () { pats.push(this); return this; };
for (const f of ['_pianoroll', '_punchcard', '_scope']) Pattern.prototype[f] = function () { return this; };
globalThis.sliderWithID = (id, v) => core.pure(v); let cpm = 0; globalThis.setcpm = (x) => { cpm = x; };
const code = readFileSync(process.argv[2], 'utf8');
await evaluate(code, transpiler);
const ciclos = +process.argv[3];
console.log(`cpm ${cpm.toFixed(2)}, ${pats.length} capas`);
const sonidos = new Set(); let total = 0; const porCompas = [];
for (const [i, p] of pats.entries()) {
  for (let c = 0; c < ciclos; c++) {
    const ev = p.queryArc(c, c + 1).filter(h => h.hasOnset());
    porCompas[c] = (porCompas[c] || 0) + ev.length; total += ev.length;
    for (const h of ev) { const v = h.value; sonidos.add(v.s ?? '(sin s)'); if (v.note !== undefined && isNaN(Number(v.note)) && typeof v.note !== 'string') throw new Error('nota rara capa ' + i); }
  }
}
console.log('eventos', total, '| sonidos:', [...sonidos].join(' '));
console.log('eventos por compás:', porCompas.join(' '));

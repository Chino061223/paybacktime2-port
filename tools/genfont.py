#!/usr/bin/env python3
"""Genera compat/font8x8.inc a partir de font8x8_basic.h (dominio público, D. Hepper).

La BIOS del PC guarda su fuente 8x8 en F000:FA6E con el bit más significativo
a la izquierda; font8x8 usa el bit menos significativo a la izquierda, por eso
se invierten los bits de cada fila."""
import re, sys
src = open(sys.argv[1]).read()
rows = [int(x, 16) for x in re.findall(r'0x([0-9A-Fa-f]{2})', src)]
assert len(rows) == 128 * 8, len(rows)
rev = lambda b: int(f'{b:08b}'[::-1], 2)
out = ['{ Generado por tools/genfont.py: fuente 8x8 de dominio público (font8x8, D. Hepper) }',
       'const BiosFont8x8: array[0..128*8-1] of byte = (']
for ch in range(128):
    vals = ','.join(f'${rev(b):02x}' for b in rows[ch*8:ch*8+8])
    out.append('  ' + vals + (',' if ch < 127 else ''))
out.append(');')
open(sys.argv[2], 'w').write('\n'.join(out) + '\n')

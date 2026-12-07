#!/usr/bin/env python3
"""Estadísticas del port: cuánto del código original se conservó.

Compara, archivo por archivo, el código original (build/upstream/src), el
resultado de la conversión automática y el código final (build/src, después
de patches/port.patch).  Solo cuenta los archivos que realmente se compilan
(los que tienen .ppu/.o en build/obj tras scripts/build-linux.sh).

Uso:  python3 tools/estadisticas.py [--markdown]
"""
import difflib
import os
import subprocess
import sys
import tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(RAIZ, 'build')
PROGRAMAS = ['pt2', '3dgame', 'grouped', 'weaponed', 'itemed', 'mapedit', 'setup']


def leer(ruta):
    with open(ruta, 'rb') as f:
        t = f.read().decode('latin-1').replace('\r\n', '\n').replace('\r', '\n')
    return t.split('\n')


def cambios(a, b):
    """(líneas de a que se conservan, cambiadas/borradas en a, añadidas en b)"""
    sm = difflib.SequenceMatcher(None, a, b, autojunk=False)
    igual = sum(i2 - i1 for op, i1, i2, j1, j2 in sm.get_opcodes() if op == 'equal')
    añadidas = sum(j2 - j1 for op, i1, i2, j1, j2 in sm.get_opcodes() if op in ('insert', 'replace'))
    return igual, len(a) - igual, añadidas


def main():
    md = '--markdown' in sys.argv
    src = os.path.join(BUILD, 'src')
    up = os.path.join(BUILD, 'upstream', 'src')
    obj = os.path.join(BUILD, 'obj')
    if not os.path.isdir(obj):
        sys.exit('Primero ejecute scripts/build-linux.sh')
    usados = {os.path.splitext(n)[0].lower() for n in os.listdir(obj) if n.endswith('.ppu')}
    usados |= set(PROGRAMAS)
    originales = {n.lower(): n for n in os.listdir(up) if n.lower().endswith('.pas')}

    with tempfile.TemporaryDirectory() as tmp:
        conv = os.path.join(tmp, 'conv')
        subprocess.run([sys.executable, os.path.join(RAIZ, 'tools', 'convertir.py'), up, conv],
                       check=True, stdout=subprocess.DEVNULL)
        filas = []
        for nombre in sorted(originales):
            base = nombre[:-4]
            if base not in usados:
                continue
            o = leer(os.path.join(up, originales[nombre]))
            c = leer(os.path.join(conv, nombre))
            f = leer(os.path.join(src, nombre))
            _, auto, _ = cambios(o, c)
            _, manual, _ = cambios(c, f)
            intactas, total_cambio, nuevas = cambios(o, f)
            filas.append((nombre, len(o), intactas, auto, manual, nuevas))

    compat = []
    for n in sorted(os.listdir(os.path.join(RAIZ, 'compat'))):
        if n.endswith(('.pas', '.inc')):
            compat.append((n, len(leer(os.path.join(RAIZ, 'compat', n)))))

    T = [sum(x[i] for x in filas) for i in range(1, 6)]
    if md:
        print('| Archivo | Líneas originales | Sin tocar | Cambiadas por convertir.py | Cambiadas a mano (port.patch) |')
        print('|---|---:|---:|---:|---:|')
        for n, tot, ok, au, ma, _ in filas:
            print(f'| {n} | {tot} | {ok} ({100*ok/tot:.1f}%) | {au} | {ma} |')
        print(f'| **Total** | **{T[0]}** | **{T[1]} ({100*T[1]/T[0]:.1f}%)** | **{T[2]}** | **{T[3]}** |')
        print()
        print('| Capa de compatibilidad (código nuevo) | Líneas |')
        print('|---|---:|')
        for n, l in compat:
            print(f'| compat/{n} | {l} |')
        print(f'| **Total** | **{sum(l for _, l in compat)}** |')
    else:
        print(f'{"archivo":16} {"orig":>7} {"intactas":>9} {"auto":>6} {"manual":>7}')
        for n, tot, ok, au, ma, _ in filas:
            print(f'{n:16} {tot:7} {ok:9} {au:6} {ma:7}')
        print(f'{"TOTAL":16} {T[0]:7} {T[1]:9} {T[2]:6} {T[3]:7}   '
              f'({100*T[1]/T[0]:.1f}% del código original se compila sin cambios)')
        print(f'compat/: {sum(l for _, l in compat)} líneas nuevas en {len(compat)} archivos')


if __name__ == '__main__':
    main()

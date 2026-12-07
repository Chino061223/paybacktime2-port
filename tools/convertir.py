#!/usr/bin/env python3
"""convertir.py - Conversión automática del código Turbo Pascal 7 de
PaybackTime 2 a código compilable con Free Pascal (paso 1 del port).

Uso:  python3 tools/convertir.py <src-original> <src-destino>

Qué hace (todo mecánico y reproducible; los cambios que requieren criterio
humano van después en patches/port.patch):

 1. Copia los .PAS con el nombre en minúsculas (Free Pascal busca las
    unidades en minúsculas en sistemas que distinguen mayúsculas) y convierte
    los finales de línea CRLF de DOS a LF.  El texto se conserva en CP437.
 2. mem[s:o], memw[s:o], meml[s:o]  ->  MemB(s,o)^, MemW(s,o)^, MemL(s,o)^
    (Free Pascal no admite la sintaxis segmento:desplazamiento fuera de DOS).
 3. port[p] := v  ->  OutPortB(p, v)      y      port[p]  ->  InPortB(p)
    portw[p] := v ->  OutPortW(p, v)
 4. Bloques asm de una línea que son llamadas a la BIOS conocidas
    (leer tecla con INT 16h, cambiar modo de video con INT 10h) se
    sustituyen por la llamada equivalente de la unidad dosemu.
 5. Añade la unidad dosemu al final de cada cláusula uses, para que Seg, Ofs,
    Ptr, GetMem, FreeMem y Assign usen la memoria y los archivos emulados.
 6. Comenta las directivas {$L archivo.OBJ}: el ensamblador de 16 bits se
    reescribió en Pascal (compat/asmtools.pas); las declaraciones "external"
    de esas rutinas pasan a "external name 'PT2_...'" y se añade asmtools
    a la cláusula uses para enlazarlas.

Al final imprime un resumen con el número de cambios de cada tipo.
"""
import os
import re
import sys
from collections import Counter

stats = Counter()

# ---------------------------------------------------------------------------
# Separación de código, comentarios y cadenas
# ---------------------------------------------------------------------------

def split_code(text):
    """Devuelve una lista de (es_codigo, trozo)."""
    parts = []
    i, n = 0, len(text)
    buf = []
    while i < n:
        c = text[i]
        if c == '{':
            j = text.find('}', i)
            j = n if j < 0 else j + 1
            kind = False
        elif text.startswith('(*', i):
            j = text.find('*)', i + 2)
            j = n if j < 0 else j + 2
            kind = False
        elif text.startswith('//', i):
            j = text.find('\n', i)
            j = n if j < 0 else j
            kind = False
        elif c == "'":
            j = i + 1
            while j < n:
                if text[j] == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        j += 2
                        continue
                    break
                if text[j] == '\n':
                    break
                j += 1
            j = min(n, j + 1)
            kind = False
        else:
            buf.append(c)
            i += 1
            continue
        if buf:
            parts.append((True, ''.join(buf)))
            buf = []
        parts.append((kind, text[i:j]))
        i = j
    if buf:
        parts.append((True, ''.join(buf)))
    return parts


def mask(text):
    """Sustituye comentarios y cadenas por marcadores para poder usar
    expresiones regulares sin tocar su contenido."""
    saved = []
    out = []
    for is_code, chunk in split_code(text):
        if is_code:
            out.append(chunk)
        else:
            saved.append(chunk)
            out.append('\x01%d\x02' % (len(saved) - 1))
    return ''.join(out), saved


def unmask(text, saved):
    return re.sub('\x01(\\d+)\x02', lambda m: saved[int(m.group(1))], text)

# ---------------------------------------------------------------------------
# Transformaciones
# ---------------------------------------------------------------------------

def match_bracket(s, i, open_c='[', close_c=']'):
    """s[i] == open_c; devuelve el índice del cierre correspondiente."""
    depth = 0
    pairs = {'[': ']', '(': ')'}
    stack = []
    for j in range(i, len(s)):
        c = s[j]
        if c in pairs:
            stack.append(pairs[c])
        elif c in ')]':
            if not stack or stack.pop() != c:
                return -1
            if not stack:
                return j
    return -1


def top_level_split(s, sep):
    depth = 0
    for k, c in enumerate(s):
        if c in '([':
            depth += 1
        elif c in ')]':
            depth -= 1
        elif c == sep and depth == 0:
            return s[:k], s[k + 1:]
    return None


MEM_RE = re.compile(r'(?<![A-Za-z0-9_.])(mem|memw|meml)\s*\[', re.I)


def conv_mem(code):
    out = []
    pos = 0
    while True:
        m = MEM_RE.search(code, pos)
        if not m:
            out.append(code[pos:])
            break
        lb = m.end() - 1
        rb = match_bracket(code, lb)
        if rb < 0:
            out.append(code[pos:m.end()])
            pos = m.end()
            continue
        inner = code[lb + 1:rb]
        sp = top_level_split(inner, ':')
        if sp is None:
            out.append(code[pos:m.end()])
            pos = m.end()
            continue
        s, o = conv_mem(sp[0]).strip(), conv_mem(sp[1]).strip()
        func = {'mem': 'MemB', 'memw': 'MemW', 'meml': 'MemL'}[m.group(1).lower()]
        out.append(code[pos:m.start()])
        out.append('%s(%s,%s)^' % (func, s, o))
        stats['mem[seg:ofs] -> MemB/MemW/MemL'] += 1
        pos = rb + 1
    return ''.join(out)


PORT_RE = re.compile(r'(?<![A-Za-z0-9_.])(port|portw)\s*\[', re.I)
STMT_END_RE = re.compile(r';|\b(end|else|until)\b', re.I)


def conv_port(code):
    out = []
    pos = 0
    while True:
        m = PORT_RE.search(code, pos)
        if not m:
            out.append(code[pos:])
            break
        lb = m.end() - 1
        rb = match_bracket(code, lb)
        addr = code[lb + 1:rb].strip()
        rest = code[rb + 1:]
        a = re.match(r'\s*:=', rest)
        out.append(code[pos:m.start()])
        if a:
            # asignación: el valor llega hasta ';' o end/else/until al nivel 0
            start = rb + 1 + a.end()
            depth = 0
            k = start
            while k < len(code):
                c = code[k]
                if c in '([':
                    depth += 1
                elif c in ')]':
                    depth -= 1
                if depth == 0:
                    if c == ';':
                        break
                    w = re.match(r'(end|else|until)\b', code[k:], re.I)
                    if w and not re.match(r'[A-Za-z0-9_]', code[k - 1]):
                        break
                k += 1
            value = code[start:k].strip()
            if m.group(1).lower() == 'portw':
                out.append('OutPortW(%s, %s)' % (addr, value))
                stats['portw[] := v -> OutPortW'] += 1
            else:
                out.append('OutPortB(%s, %s)' % (addr, value))
                stats['port[] := v -> OutPortB'] += 1
            pos = k
        else:
            out.append('InPortB(%s)' % addr)
            stats['port[] -> InPortB'] += 1
            pos = rb + 1
    return ''.join(out)


def norm_asm(body):
    """Normaliza instrucciones: minúsculas, sin espacios extra, números
    hexadecimales como 16h en lugar de $16."""
    ins = []
    body = re.sub('\x01\\d+\x02', ' ', body)   # comentarios dentro del bloque
    for part in re.split(r'[;\n]', body):
        p = ' '.join(part.lower().split())
        if not p:
            continue
        p = re.sub(r'\$([0-9a-f]+)', lambda m: '%xh' % int(m.group(1), 16), p)
        p = re.sub(r'\b0*([0-9a-f]+)h\b', lambda m: '%xh' % int(m.group(1), 16), p)
        p = re.sub(r'\s*,\s*', ',', p)
        ins.append(p)
    return ins


ASM_BLOCK_RE = re.compile(r'(\bassembler\s*;\s*)?\basm\b(.*?)\bend\b', re.I | re.S)


def asm_replacement(ins):
    """Devuelve el código Pascal equivalente o None si no es un caso conocido."""
    s = ';'.join(ins)
    # INT 16h, AH=0: esperar tecla; opcionalmente guardar el código de exploración
    m = re.fullmatch(r'(?:xor ax,ax|mov ah,0|mov ax,0);int 16h(?:;mov ([a-z_0-9]+),ah)?', s)
    if m:
        stats['asm INT 16h (leer tecla) -> BiosReadKey'] += 1
        if m.group(1):
            return 'SetByte(%s, Hi(BiosReadKey))' % m.group(1)
        return 'BiosReadKey'
    # INT 16h, AH=0 guardando el carácter (AL) y el código (AH)
    m = re.fullmatch(r'(?:xor ax,ax|mov ah,0|mov ax,0);int 16h;mov (\w+),al;mov (\w+),ah', s)
    if m:
        stats['asm INT 16h (leer tecla) -> BiosReadKey'] += 1
        return 'BiosReadKeyTo(%s, %s)' % (m.group(1), m.group(2))
    # leer el estado de Mayús en el área de datos de la BIOS (0040:0017)
    m = re.fullmatch(r'mov cx,ds;mov ax,40h;mov ds,ax;mov al,\[17h\];and al,3;mov (\w+),al;mov ds,cx', s)
    if m:
        stats['asm leer 0040:0017 (Mayús) -> MemB($40,$17)'] += 1
        return 'SetByte(%s, MemB($40,$17)^ and 3)' % m.group(1)
    # INT 10h, AH=0: cambiar modo de video
    m = re.fullmatch(r'mov ax,([0-9a-f]+)h;int 10h', s)
    if m:
        stats['asm INT 10h (modo de video) -> BiosSetMode'] += 1
        return 'BiosSetMode($%s)' % m.group(1)
    # esperar un retrazo vertical leyendo el puerto 3DAh
    if re.fullmatch(r'mov dx,3dah;@(\w+):in al,dx;test al,8;jz @\1;@(\w+):in al,dx;test al,8;jnz @\2', s):
        stats['asm espera de retrazo VGA (3DAh) -> VRetrace'] += 1
        return 'VRetrace'
    # fin de interrupción al PIC 8259 (solo tenía sentido dentro de un manejador)
    if s == 'mov al,20h;out 20h,al':
        stats['asm EOI al PIC 8259 -> (nada)'] += 1
        return '{ PORT: EOI al PIC }'
    # reprogramar el temporizador 8253 (canal 0) para el reproductor de música
    if re.fullmatch(r'cli;push ax;push cx;mov al,36h;out 43h,al;.*;out 40h,al;.*;out 40h,al;.*;sti', s):
        stats['asm reprogramar temporizador 8253 -> (nada)'] += 1
        return '{ PORT: temporizador 8253 }'
    # INT 21h AH=35h / AH=25h: leer o instalar un vector de interrupción
    if re.fullmatch(r'mov ah,35h;mov al,\w+;int 21h;mov \w+,es;mov \w+,bx', s):
        stats['asm INT 21h AH=35h (leer vector) -> (nada)'] += 1
        return '{ PORT: INT 21h AH=35h }'
    if re.fullmatch(r'push ds;mov ah,25h;mov al,\w+;mov dx,\w+;mov ds,\w+;int 21h;pop ds', s):
        stats['asm INT 21h AH=25h (instalar vector) -> (nada)'] += 1
        return '{ PORT: INT 21h AH=25h }'
    # restaurar el temporizador a 18.2 Hz y poner en hora el reloj de DOS
    if re.fullmatch(r'mov al,54;out 43h,al;.*mov ah,2dh;int 21h', s):
        stats['asm restaurar temporizador y hora de DOS -> (nada)'] += 1
        return '{ PORT: restaurar temporizador 8253 y hora de DOS }'
    # INT 10h AH=2: posición del cursor de texto (sin efecto en el port)
    if re.fullmatch(r'mov ah,2;(?:mov dh,\w+;mov dl,\w+;mov bh,0|xor dx,dx;xor bx,bx);int 10h', s):
        stats['asm INT 10h AH=2 (cursor) -> (nada)'] += 1
        return '{ PORT: INT 10h AH=2 }'
    return None


def conv_asm(code):
    def repl(m):
        ins = norm_asm(m.group(2))
        r = asm_replacement(ins)
        if r is None:
            return m.group(0)
        if m.group(1):
            # procedimiento "assembler": su cuerpo pasa a ser un bloque begin..end
            return 'begin ' + r + ' end'
        return r
    return ASM_BLOCK_RE.sub(repl, code)


USES_RE = re.compile(r'(?<![A-Za-z0-9_])uses\b([^;]*);', re.I)


def conv_uses(code, is_program, extra=()):
    count = [0]
    add = ''.join(',' + u for u in extra) + ',dosemu'

    def repl(m):
        count[0] += 1
        units = m.group(1)
        if re.search(r'\bdosemu\b', units, re.I):
            return m.group(0)
        stats['uses + dosemu'] += 1
        return 'uses%s%s;' % (units.rstrip(), add)
    new = USES_RE.sub(repl, code, count=1)
    if count[0] == 0:
        stats['uses dosemu (cláusula nueva)'] += 1
        clause = 'uses ' + add[1:] + ';'
        if is_program:
            # después de la cabecera "program x;" o al principio
            m = re.search(r'\bprogram\s+[A-Za-z0-9_]+\s*(\([^)]*\))?\s*;', new, re.I)
            if m:
                return new[:m.end()] + '\n' + clause + new[m.end():]
            return clause + '\n' + new
        m = re.search(r'\binterface\b', new, re.I)
        return new[:m.end()] + '\n' + clause + new[m.end():]
    return new


def conv_link(text):
    def repl(m):
        stats['{$L *.OBJ} comentado'] += 1
        return '{ PORT: ensamblador reescrito en compat/asmtools.pas: $L ' + m.group(1) + ' }'
    return re.sub(r'\{\$L\s+([^}]*)\}', repl, text, flags=re.I)


KEYPRESS_RE = re.compile(
    r'function\s+keypress\s*:\s*boolean\s*;\s*label\s+(\w+)\s*;\s*begin\s+asm\s+mov\s+ah\s*,\s*1\s*;'
    r'\s*int\s+\$?16h?\s*;\s*jnz\s+\1\s+end\s*;\s*keypress\s*:=\s*false\s*;\s*\1\s*:\s*end\s*;', re.I)


def conv_keypress(code):
    def repl(m):
        stats['función keypress (INT 16h AH=1) -> BiosKeyReady'] += 1
        return 'function keypress:boolean;begin keypress:=BiosKeyReady;end;'
    return KEYPRESS_RE.sub(repl, code)


INTERRUPT_RE = re.compile(r'(procedure\s+(\w+)\s*;)\s*interrupt\s*;', re.I)
HANDLER_ADDR_RE = re.compile(r'seg\(\s*(\w+)\s*\)\s*,\s*ofs\(\s*\1\s*\)', re.I)


def conv_interrupt(code):
    """Los manejadores de interrupción (para el reloj del reproductor de
    música) no se instalan en el port: quedan como procedimientos normales
    y la dirección que se pasaba a setvect se sustituye por 0,0."""
    handlers = []

    def repl(m):
        handlers.append(m.group(2).lower())
        stats['procedimiento "interrupt" -> normal'] += 1
        return m.group(1) + ' { PORT: era un manejador de interrupción }'
    code = INTERRUPT_RE.sub(repl, code)

    def repl2(m):
        if m.group(1).lower() not in handlers:
            return m.group(0)
        stats['dirección de manejador seg(p),ofs(p) -> 0,0'] += 1
        return '0,0'
    return HANDLER_ADDR_RE.sub(repl2, code)


ASMTOOLS_NAMES = {'wipe', 'put2d', 'clear', 'clear1', 'fastp', 'fastp_586', 'inter_low_level',
                  'init_fastp_586', 'fontxy', 'fontxyt', 'sfontxy', 'sfontxyt', 'move_custom',
                  'vidmode', 'routestart'}
EXTERNAL_RE = re.compile(r'((?:procedure|function)\s+(\w+)\s*(?:\([^)]*\))?\s*(?::\s*\w+\s*)?;\s*)external\s*;', re.I)


def conv_external(code):
    """Las rutinas de ASMTOOLS.OBJ / ROUTE.OBJ se enlazan ahora con su
    traducción a Pascal (compat/asmtools.pas), que las exporta como PT2_*."""
    found = [False]

    def repl(m):
        name = m.group(2).lower()
        if name not in ASMTOOLS_NAMES:
            return m.group(0)
        found[0] = True
        stats['external (ASMTOOLS/ROUTE.OBJ) -> asmtools.pas'] += 1
        return "%sexternal name 'PT2_%s';" % (m.group(1), name.upper())
    return EXTERNAL_RE.sub(repl, code), found[0]


def convert(text, is_program):
    text = conv_link(text)
    code, saved = mask(text)
    code, uses_asm = conv_external(code)
    code = conv_interrupt(code)
    code = conv_keypress(code)
    code = conv_asm(code)
    code = conv_mem(code)
    code = conv_port(code)
    code = conv_uses(code, is_program, ['asmtools'] if uses_asm else [])
    return unmask(code, saved)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    files = sorted(f for f in os.listdir(src) if f.upper().endswith('.PAS'))
    for f in files:
        raw = open(os.path.join(src, f), 'rb').read().decode('cp437')
        raw = raw.replace('\r\n', '\n').rstrip('\x1a')
        unit = re.search(r'^\s*unit\s', raw, re.I | re.M) is not None
        out = convert(raw, not unit)
        open(os.path.join(dst, f.lower()), 'wb').write(out.encode('cp437'))
        stats['archivos convertidos'] += 1
    width = max(len(k) for k in stats)
    print('Resumen de la conversión automática:')
    for k, v in sorted(stats.items()):
        print('  %-*s %5d' % (width, k, v))


if __name__ == '__main__':
    main()

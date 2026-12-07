#!/usr/bin/env python3
"""Convierte capturas PPM del port (320x200) a PNG ampliado x3, sin dependencias."""
import struct, sys, zlib

def convert(src, dst, scale=3):
    data = open(src, 'rb').read()
    parts = data.split(b'\n', 3)
    w, h = map(int, parts[1].split())
    px = parts[3]
    rows = []
    for y in range(h):
        row = px[y * w * 3:(y + 1) * w * 3]
        big = b''.join(row[x * 3:x * 3 + 3] * scale for x in range(w))
        rows.extend([b'\x00' + big] * scale)
    def chunk(t, c):
        return struct.pack('>I', len(c)) + t + c + struct.pack('>I', zlib.crc32(t + c) & 0xffffffff)
    png = (b'\x89PNG\r\n\x1a\n'
           + chunk(b'IHDR', struct.pack('>IIBBBBB', w * scale, h * scale, 8, 2, 0, 0, 0))
           + chunk(b'IDAT', zlib.compress(b''.join(rows), 6)) + chunk(b'IEND', b''))
    open(dst, 'wb').write(png)

if __name__ == '__main__':
    for f in sys.argv[1:]:
        convert(f, f.rsplit('.', 1)[0] + '.png')

# Herramientas y scripts del port

## Herramientas de terceros

| Herramienta | Versión | Uso |
|---|---|---|
| [Free Pascal](https://www.freepascal.org/) | 3.2.2 | compilador; el modo `-Mtp` acepta el dialecto de Turbo Pascal 7 |
| [SDL2](https://www.libsdl.org/) | 2.x | ventana, video, teclado y sonido multiplataforma |
| Python | 3.8 o mayor | herramientas de conversión (solo biblioteca estándar) |
| Git | 2.x | descarga del original y aplicación del parche |
| Docker + `debian:bookworm` | — | probar la compilación en un sistema Debian limpio |
| Wine | — | probar los ejecutables de Windows desde Linux |
| GDB | — | depurar fallos de memoria durante el port (`fpc -gl`) |

## Scripts de compilación (`scripts/`)

| Archivo | Descripción |
|---|---|
| `build-linux.sh` | compilación completa en Linux: descarga, conversión, parche, compilación y armado de `dist/` |
| `build-windows.ps1` | lo mismo para Windows en PowerShell; además descarga `SDL2.dll` |
| `upstream.env` | URL del repositorio original y commit exacto usado; garantiza que el resultado siempre sea el mismo |

## Herramientas propias (`tools/`)

### `convertir.py` — conversión automática

Recibe la carpeta `src/` del original y produce una copia convertida. No
cambia la lógica del juego; solo sustituye construcciones que dependen del
hardware de un PC con DOS por llamadas a la capa de compatibilidad:

| Construcción original | Conversión | Veces |
|---|---|---:|
| `mem[seg:ofs]`, `memw[...]`, `meml[...]` | `MemB(seg,ofs)^`, `MemW`, `MemL` | 1227 |
| `port[$3C8] := v` | `OutPortB($3C8, v)` | 96 |
| `port[$3DA]` | `InPortB($3DA)` | 27 |
| `portw[...] := v` | `OutPortW(...)` | 13 |
| `asm mov ah,0; int 16h ... end` (leer tecla) | `BiosReadKey` | 87 |
| `asm mov ax,13h; int 10h end` (modo de video) | `BiosSetMode($13)` | 44 |
| bucle de espera del retrazado vertical (`in al,dx` sobre 3DAh) | `VRetrace` | 8 |
| fin de interrupción, reprogramar el 8253, `INT 21h` 25h/35h | comentario `{ PORT: ... }` | — |
| procedimientos `interrupt` | procedimientos normales | 11 |
| `{$L ASMTOOLS.OBJ}` + declaraciones `external` | `external name 'PT2_...'` (ver `compat/asmtools.pas`) | 46 |
| `uses crt, dos` | se añade `dosemu` | 44 |

Además convierte los nombres de archivo a minúsculas y los saltos de línea
CRLF a LF. Conserva la codificación CP437 del original. Antes de buscar
patrones oculta los comentarios y las cadenas, para no modificar texto. Al
final muestra cuántas veces aplicó cada regla.

### `estadisticas.py` — cuánto del original se conserva

Compara el original, la conversión automática y el código final, y cuenta las
líneas intactas, las cambiadas automáticamente y las cambiadas a mano. Con
`--markdown` imprime la tabla que aparece en el README.

### Herramientas de desarrollo

| Archivo | Uso |
|---|---|
| `regenerar.sh` | regenera `work/src` (conversión + parche) como un repositorio git local para seguir editando a mano |
| `exportar-parche.sh` | guarda las ediciones manuales de `work/src` en `patches/port.patch` |
| `genfont.py` | genera `compat/font8x8.inc` (fuente 8x8 de dominio público que sustituye la ROM de la VGA) |
| `ppm2png.py` | convierte las capturas `.ppm` del juego a PNG |

Flujo de trabajo para modificar el port:

```sh
git clone https://github.com/nnevatie/paybacktime2 work/upstream
git -C work/upstream checkout $(grep COMMIT scripts/upstream.env | cut -d= -f2)
tools/regenerar.sh             # crea work/src
# ... editar work/src/*.pas y compilar ...
tools/exportar-parche.sh       # actualiza patches/port.patch
scripts/build-linux.sh         # comprobar que todo se reconstruye desde cero
```

## Capa de compatibilidad (`compat/`)

Código nuevo, escrito para este port:

| Unidad | Sustituye a | Contenido |
|---|---|---|
| `dosemu.pas` | DOS, BIOS, VGA, 8253 | memoria de 1 MB con direcciones segmento:desplazamiento, `GetMem` por párrafos, VGA 13h/12h con paleta DAC, teclado BIOS, temporizador de 70 Hz, archivos de DOS (mayúsculas, `\`), `FindFirst`, `Exec`, capturas |
| `asmtools.pas` | `ASMTOOLS.ASM`, `ROUTE.ASM` | traducción a Pascal de las rutinas de dibujo (sprites, iluminación, fuentes) y del buscador de caminos de la IA |
| `sdlaudio.pas` | Sound Blaster + DMA | reproducción de los efectos PCM de 8 bits con SDL2 |
| `sdl2min.pas` | — | declaraciones mínimas de SDL2 (sin dependencias de terceros) |
| `crt.pas` | unidad `Crt` de Turbo Pascal | `ReadKey`, `KeyPressed`, `Delay` conectados a SDL2 |
| `overlay.pas`, `memory.pas` | unidades `Overlay` y `Memory` | los overlays no hacen falta con 64 bits; se dejan vacías |
| `font8x8.inc` | ROM de fuentes VGA en F000:FA6E | fuente 8x8 de dominio público |

### ¿Por qué emular la memoria segmentada?

El juego usa la memoria como en el modo real de un 8086: pide bloques de 64 KB
con `GetMem`, se queda con su **segmento** (`seg(p^)`) y después escribe con
`mem[segmento:desplazamiento]`. Además depende de que el desplazamiento dé la
vuelta en 16 bits. Reescribir esto en todo el juego habría cambiado miles de
líneas. En su lugar, `dosemu` reserva 1 MB + 64 KB y ofrece las mismas reglas:

- dirección lineal = segmento × 16 + desplazamiento;
- `GetMem` alinea a párrafos (16 bytes);
- la VGA está en A000:0000.

Así el código original funciona casi sin cambios.

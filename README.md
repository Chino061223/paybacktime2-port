# PaybackTime 2 — port nativo a Linux y Windows

Recompilación del juego de estrategia por turnos **PaybackTime 2** (1997, MS-DOS)
para **Linux** y **Windows** modernos, a partir de su código fuente original
en Turbo Pascal 7 y ensamblador i386.

| | Original (1997) | Este port |
|---|---|---|
| Sistema | MS-DOS (modo real, 16 bits) | Linux y Windows (64 bits) |
| Compilador | Borland Turbo Pascal 7 + TASM | Free Pascal 3.2.2 (`-Mtp`) |
| Video | VGA modo 13h / 12h, puertos 3C8h-3DAh | SDL2 (ventana escalable 4:3) |
| Teclado | BIOS INT 16h, IRQ 1 | eventos SDL2 → cola de BIOS emulada |
| Sonido | Sound Blaster por DMA | SDL2 audio |
| Rutinas críticas | ensamblador 16 bits (`ASMTOOLS.ASM`, `ROUTE.ASM`) | traducidas a Pascal (`compat/asmtools.pas`) |

| Menú principal | Batalla |
|---|---|
| ![Menú](docs/img/menu.png) | ![Batalla](docs/img/batalla.png) |

## ¿Por qué es un port inédito?

El juego original de Niko Nevatie y Kari Luojus se liberó como dominio público
junto con su código fuente en <https://github.com/nnevatie/paybacktime2>. La
única manera de jugarlo hasta ahora era el ejecutable de DOS dentro de DOSBox.
El `PT21W32.exe` que trae el repositorio original es solo un lanzador hecho en
Delphi; el juego sigue siendo el de DOS. No existe una versión nativa para
Linux ni para Windows de 64 bits. Este repositorio la crea **recompilando el
código original**, no emulando el ejecutable.

## Compilar y jugar

### Linux (Debian, Ubuntu)

```sh
sudo apt install git python3 fpc libsdl2-dev
git clone https://github.com/Chino061223/paybacktime2-port.git paybacktime2-port
cd paybacktime2-port
scripts/build-linux.sh
dist/paybacktime2/jugar.sh
```

Instrucciones detalladas y solución de problemas: [docs/BUILD_LINUX.md](docs/BUILD_LINUX.md).

### Windows 10/11

Instale Git, Python 3 y Free Pascal 3.2.2 (win64) y luego, en PowerShell:

```powershell
git clone https://github.com/Chino061223/paybacktime2-port.git paybacktime2-port
cd paybacktime2-port
powershell -ExecutionPolicy Bypass -File scripts\build-windows.ps1
dist\paybacktime2\paybacktime2.exe
```

Instrucciones detalladas: [docs/BUILD_WINDOWS.md](docs/BUILD_WINDOWS.md).

### Controles

Todo el juego se maneja con el teclado, igual que el original:

| Tecla | Acción |
|---|---|
| Flechas | moverse por los menús, mover y girar al soldado |
| Enter | aceptar |
| Esc | volver / terminar el turno (en la batalla) |
| F1 | ayuda dentro de la batalla |
| Impr Pant | guarda una captura `captura-N.ppm` |

## Cómo funciona la recompilación

```
 código original (git, commit fijo)          scripts/upstream.env
            │
            ▼
 tools/convertir.py ── conversión automática (~1000 líneas, 100 % reproducible)
            │
            ▼
 patches/port.patch ── cambios manuales (~1100 líneas revisadas a mano)
            │
            ▼
 fpc -Mtp + compat/ ── capa de compatibilidad DOS → SDL2 (código nuevo)
            │
            ▼
 dist/paybacktime2/ ── ejecutables + datos originales del juego
```

1. **Código original sin modificar**: los scripts descargan el repositorio
   original en el commit exacto de [scripts/upstream.env](scripts/upstream.env).
   Este repositorio no copia ni altera el código del juego.
2. **Conversión automática** ([tools/convertir.py](tools/convertir.py)):
   reemplaza los accesos directos al hardware (`mem[$A000:x]`, `port[$3C8]`)
   y los bloques `asm` más comunes (leer teclado, cambiar modo de video, esperar
   el retrazado vertical, etc.) por llamadas a la capa de compatibilidad.
3. **Cambios manuales** ([patches/port.patch](patches/port.patch)): el
   ensamblador que no sigue un patrón fijo se tradujo a mano a Pascal.
   Cada cambio está marcado en el código con un comentario `{ PORT: ... }`.
4. **Capa de compatibilidad** ([compat/](compat/)): emula lo que el juego
   esperaba de DOS y del PC de 1997. Incluye:
   - 1 MB de memoria con direcciones `segmento:desplazamiento`;
   - la VGA (modos 13h y 12h planar, paleta DAC);
   - el teclado de la BIOS, el temporizador y los archivos de DOS
     (rutas con `\` y sin distinguir mayúsculas);
   - `Exec`, para que el menú abra los demás programas.

Más detalle en [docs/HERRAMIENTAS.md](docs/HERRAMIENTAS.md) y la bitácora de
problemas y soluciones en [docs/PROCESO.md](docs/PROCESO.md).

### Cuánto del código original se conserva

`python3 tools/estadisticas.py` (después de compilar) mide, archivo por
archivo, cuántas líneas del original se compilan sin cambios:

| Archivo | Líneas originales | Sin tocar | Cambiadas por convertir.py | Cambiadas a mano |
|---|---:|---:|---:|---:|
| 3dgame.pas | 817 | 719 (88.0%) | 95 | 5 |
| extunit.pas | 1592 | 1540 (96.7%) | 52 | 0 |
| gamemisc.pas | 1274 | 1099 (86.3%) | 136 | 39 |
| grouped.pas | 1253 | 1134 (90.5%) | 119 | 0 |
| itemed.pas | 364 | 327 (89.8%) | 37 | 0 |
| mapedit.pas | 1048 | 779 (74.3%) | 124 | 149 |
| pbtunit.pas | 1732 | 1646 (95.0%) | 77 | 9 |
| pt2.pas | 486 | 399 (82.1%) | 70 | 17 |
| sbunit.pas | 729 | 162 (22.2%) | 53 | 562 |
| setup.pas | 49 | 42 (85.7%) | 7 | 0 |
| varunit.pas | 2465 | 1969 (79.9%) | 183 | 318 |
| weaponed.pas | 410 | 372 (90.7%) | 38 | 0 |
| **Total** | **12219** | **10188 (83.4%)** | **991** | **1099** |

Código nuevo en `compat/`: 2012 líneas. `sbunit.pas` es el controlador de la
Sound Blaster y se reemplazó casi completo por SDL2.

## Estado

| Programa | Original | Port | Estado |
|---|---|---|---|
| Menú principal | `PT2.EXE` | `paybacktime2` | ✅ funciona |
| Batalla | `GAMEDATA\GAME1.DAT` | `pt2-3dgame` | ✅ funciona (incluye la IA de la CPU) |
| Cuartel general | `GAMEDATA\GAME2.DAT` | `pt2-grouped` | ✅ funciona |
| Tienda de armas | `GAMEDATA\GAME3.DAT` | `pt2-weaponed` | ✅ funciona |
| Tienda de objetos | `GAMEDATA\GAME4.DAT` | `pt2-itemed` | ✅ funciona |
| Editor de mapas | `GAMEDATA\GAME5.DAT` | `pt2-mapedit` | ✅ funciona |
| Configuración | `SETUP.EXE` | `pt2-setup` | ✅ compila (el port no necesita configurar la tarjeta) |
| Efectos de sonido | Sound Blaster | SDL2 | ✅ |
| Música AdLib (`RADPLAY.ASM`) | chip FM OPL2 | — | ❌ pendiente: requiere emular el chip OPL2 |
| Visor de texto | `VIEWFILE.EXE` | — | no portado: el menú no lo usa |

Probado en CachyOS (Arch), en Debian 12 (contenedor Docker limpio) y en Windows (binarios win64 ejecutados con Wine).

## Qué contiene este repositorio

Este repositorio **no incluye el código fuente ni los datos del juego**. Solo
contiene lo necesario para recompilarlo:

- **scripts** de compilación para Linux y Windows;
- **herramientas** de conversión;
- la **capa de compatibilidad** (`compat/`);
- los **cambios** (`patches/port.patch`);
- la **documentación**.

El código original se descarga del repositorio oficial
(<https://github.com/nnevatie/paybacktime2>) al ejecutar el script de
compilación. Se usa siempre el mismo commit, fijado en `scripts/upstream.env`.
Las carpetas `build/` y `dist/`, que sí contienen el código y los datos del
juego, se generan localmente y están excluidas de git (`.gitignore`).

## Estructura del repositorio

```
compat/           capa de compatibilidad DOS → SDL2 (código nuevo)
patches/          cambios manuales al código original (port.patch)
scripts/          build-linux.sh, build-windows.ps1, upstream.env
tools/            convertir.py y herramientas auxiliares
docs/             documentación
build/, dist/     se generan al compilar (no están en git)
```

## Autores

- Oscar Gabriel Rogelio Jiménez Hernández
- Roberto Joshua García Solis

## Licencia y créditos

- **PaybackTime 2** © 1994-1997 Niko Nevatie y Kari Luojus, liberado como
  dominio público: <https://github.com/nnevatie/paybacktime2>. Los datos del
  juego se descargan de ese repositorio al compilar.
- Fuente 8x8 de `compat/font8x8.inc`: *font8x8* de Daniel Hepper (dominio
  público), en sustitución de la fuente de la ROM de la VGA.
- Código del port (scripts, herramientas, `compat/`, `patches/`): dominio
  público / [Unlicense](LICENSE), igual que el juego original.

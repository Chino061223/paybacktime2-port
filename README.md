# PaybackTime 2: port nativo a Linux y Windows

Proyecto de rescate y recompilación de software abandonado. El objetivo fue
tomar un juego de MS-DOS con código fuente disponible y hacer que compile y
corra de forma **nativa** en sistemas actuales de 64 bits, sin DOSBox ni
ningún otro emulador del ejecutable original.

El juego elegido es **PaybackTime 2** (1997), un juego de táctica por turnos
estilo X-COM. Lo escribieron Niko Nevatie y Kari Luojus en **Turbo Pascal 7**
con rutinas en **ensamblador i386 de 16 bits**, y años después lo liberaron
como dominio público.

| Menú principal | Batalla |
|---|---|
| ![Menú](docs/img/menu.png) | ![Batalla](docs/img/batalla.png) |

## Por qué este juego

Buscábamos un juego que cumpliera tres condiciones:

1. que estuviera abandonado;
2. que su código estuviera disponible de forma legal;
3. que **no tuviera ya un port**.

Descartamos Prince of Persia (1989) porque ya existen varios ports.
PaybackTime 2 sí cumple las tres. El repositorio oficial
(<https://github.com/nnevatie/paybacktime2>) solo lo distribuye para DOSBox. El
`PT21W32.exe` que viene incluido parece una versión de Windows, pero al
revisarlo resulta ser un lanzador hecho en Delphi que sigue ejecutando el
juego de DOS. No encontramos ninguna versión nativa para Linux ni para Windows
de 64 bits.

Además el juego es de buen tamaño para un proyecto de semestre:

- 7 programas;
- unas 12 000 líneas de Pascal en los programas del juego;
- en todo el código fuente, 355 bloques `asm` y más de 1200 accesos directos
  a memoria.

## Compilar y jugar

### Linux

Primero hay que instalar las dependencias según la distribución:

**Debian / Ubuntu / Linux Mint / PikaOS**

```sh
sudo apt update
sudo apt install git python3 fpc libsdl2-dev
```

**Arch / CachyOS / Manjaro / EndeavourOS**

```sh
sudo pacman -S --needed git python fpc sdl2-compat
```

> En Arch, `sdl2-compat` es el paquete que hoy provee SDL2. En instalaciones
> más viejas todavía se llama `sdl2`; cualquiera de los dos funciona.

Después, en ambas distribuciones:

```sh
git clone https://github.com/Chino061223/paybacktime2-port.git
cd paybacktime2-port
scripts/build-linux.sh
dist/paybacktime2/jugar.sh
```

El script descarga el código original, lo convierte, aplica los cambios,
compila y deja el juego listo en `dist/paybacktime2/`. Sin contar la
descarga tarda menos de un minuto. Más detalles y solución de errores
comunes en [docs/BUILD_LINUX.md](docs/BUILD_LINUX.md).

### Windows

Se necesita instalar Git, Python 3 y Free Pascal 3.2.2. Los enlaces y las
opciones del instalador están en [docs/BUILD_WINDOWS.md](docs/BUILD_WINDOWS.md).
Luego, en PowerShell:

```powershell
git clone https://github.com/Chino061223/paybacktime2-port.git
cd paybacktime2-port
powershell -ExecutionPolicy Bypass -File scripts\build-windows.ps1
dist\paybacktime2\paybacktime2.exe
```

El script de Windows descarga automáticamente el `SDL2.dll` oficial.

### Controles

El juego se controla por completo con el teclado, igual que en 1997:

| Tecla | Acción |
|---|---|
| Flechas | moverse en los menús; mover y girar al soldado |
| Enter | aceptar |
| Esc | regresar; en la batalla, terminar el turno |
| F1 | ayuda durante la batalla |
| Impr Pant | captura de pantalla (`captura-N.ppm`) |

Estas son solo las teclas básicas. La guía completa (cuartel general,
despliegue, todas las teclas de la batalla, cómo disparar y consejos) está en
**[docs/COMO_JUGAR.md](docs/COMO_JUGAR.md)**.

## Cómo lo resolvimos

Lo primero que hicimos fue medir qué tan atado al hardware estaba el código.
El juego escribe directo en la memoria de video (`mem[$A000:x]`), programa la
paleta de la VGA por puertos de E/S, lee el teclado con interrupciones de la
BIOS y usa la Sound Blaster por DMA. Nada de eso existe en un sistema
operativo moderno.

Había dos caminos posibles:

- **Reescribir todo a mano.** Se perdía casi todo el código original y no
  había forma de comprobar que el resultado fuera equivalente.
- **Emular solo lo que el juego espera del PC y automatizar los cambios
  repetitivos.** Fue el camino que elegimos.

El resultado es este pipeline:

```
 código original (commit fijo)            scripts/upstream.env
            │
            ▼
 tools/convertir.py ── conversión automática (991 líneas, reproducible)
            │
            ▼
 patches/port.patch ── cambios manuales (1099 líneas)
            │
            ▼
 fpc -Mtp + compat/ ── capa de compatibilidad DOS → SDL2
            │
            ▼
 dist/paybacktime2/ ── ejecutables + datos originales del juego
```

1. **Código original sin tocar.** El script descarga siempre el mismo commit
   del repositorio oficial. Así cualquiera obtiene exactamente el mismo
   resultado, y el código del juego no tiene que estar en este repositorio.
2. **Conversión automática** ([tools/convertir.py](tools/convertir.py)). Es
   un script de Python que reconoce patrones y los cambia por llamadas a la
   capa de compatibilidad:
   - `mem[seg:ofs]` → `MemB(seg, ofs)^`;
   - `port[$3C8] := v` → `OutPortB($3C8, v)`;
   - bloques `asm` típicos, como leer una tecla con `int 16h`, cambiar el modo
     de video con `int 10h` o esperar el retrazado vertical.

   Antes de buscar patrones oculta los comentarios y las cadenas para no
   romper texto.
3. **Cambios manuales** ([patches/port.patch](patches/port.patch)). El
   ensamblador que no seguía ningún patrón lo tradujimos a Pascal a mano. Cada
   cambio está marcado en el código con `{ PORT: ... }` para que se pueda
   revisar.
4. **Capa de compatibilidad** ([compat/](compat/)). Es el código nuevo:
   - 1 MB de memoria con direcciones `segmento:desplazamiento`, para que los
     punteros de 16 bits del juego sigan funcionando;
   - la VGA en modo 13h y en modo 12h planar, con su paleta;
   - el teclado de la BIOS;
   - el temporizador;
   - el manejo de archivos de DOS (rutas con `\` y sin distinguir mayúsculas);
   - `Exec`, para que el menú pueda abrir los demás programas;
   - la traducción a Pascal de `ASMTOOLS.ASM` y `ROUTE.ASM`. Este último es
     el buscador de caminos que usa la IA.

La lista de herramientas está en [docs/HERRAMIENTAS.md](docs/HERRAMIENTAS.md).
En [docs/PROCESO.md](docs/PROCESO.md) dejamos la bitácora con los problemas que
fueron apareciendo y cómo los resolvimos.

### Cuánto del código original se conserva

Queríamos poder demostrar que esto es una **recompilación** y no una
reescritura, así que hicimos un script que lo mide:
`python3 tools/estadisticas.py` (se ejecuta después de compilar).

| Archivo | Líneas originales | Sin tocar | Cambiadas por convertir.py | Cambiadas a mano |
|---|---:|---:|---:|---:|
| 3dgame.pas | 817 | 719 (88.0%) | 95 | 5 |
| extunit.pas | 1592 | 1540 (96.7%) | 52 | 0 |
| gamemisc.pas | 1274 | 1099 (86.3%) | 136 | 39 |
| grouped.pas | 1253 | 1134 (90.5%) | 119 | 0 |
| itemed.pas | 364 | 327 (89.8%) | 37 | 0 |
| mapedit.pas | 1048 | 779 (74.3%) | 124 | 149 |
| pbtunit.pas | 1732 | 1646 (95.0%) | 77 | 9 |
| pt2.pas | 486 | 394 (81.1%) | 70 | 17 |
| sbunit.pas | 729 | 162 (22.2%) | 53 | 562 |
| setup.pas | 49 | 42 (85.7%) | 7 | 0 |
| varunit.pas | 2465 | 1969 (79.9%) | 183 | 318 |
| weaponed.pas | 410 | 372 (90.7%) | 38 | 0 |
| **Total** | **12219** | **10183 (83.3%)** | **991** | **1099** |

El 83.3% del código original se compila sin ningún cambio. El archivo más
modificado es `sbunit.pas`: era el controlador de la Sound Blaster, programado
casi todo en código máquina, y lo reemplacé por audio de SDL2. La capa de
compatibilidad suma 2014 líneas nuevas.

## Estado actual

| Programa | Original | Port | Estado |
|---|---|---|---|
| Menú principal | `PT2.EXE` | `paybacktime2` | Funciona; en *Project Credits* agregamos una pantalla con los créditos del port |
| Batalla | `GAMEDATA\GAME1.DAT` | `pt2-3dgame` | Funciona, incluida la IA de la CPU |
| Cuartel general | `GAMEDATA\GAME2.DAT` | `pt2-grouped` | Funciona |
| Editor de armas | `GAMEDATA\GAME3.DAT` | `pt2-weaponed` | Funciona |
| Editor de objetos y armaduras | `GAMEDATA\GAME4.DAT` | `pt2-itemed` | Funciona |
| Editor de mapas | `GAMEDATA\GAME5.DAT` | `pt2-mapedit` | Funciona |
| Configuración | `SETUP.EXE` | `pt2-setup` | Compila; en el port no hace falta configurar la tarjeta de sonido |
| Efectos de sonido | Sound Blaster | SDL2 | Funciona |
| Música | `RADPLAY.ASM` (AdLib) | — | Pendiente: necesita un emulador del chip FM OPL2 |
| Visor de texto | `VIEWFILE.EXE` | — | No portado; el menú nunca lo usa |

Lo probamos en tres entornos:

- **CachyOS** (Arch), donde lo desarrollamos;
- **Debian 12** en un contenedor Docker limpio, siguiendo estas mismas
  instrucciones desde cero, para asegurar que funcionan en una instalación
  nueva;
- **Debian sid** (la base de PikaOS) en Docker, clonando el repositorio
  desde GitHub;
- **Windows de 64 bits**: compilamos los ejecutables win64 y los corrimos con Wine.

Para las pruebas agregamos un modo sin ventana que simula pulsaciones de
teclas y guarda capturas de pantalla. Con él pudimos recorrer automáticamente
todo el flujo, desde el menú hasta el turno de la CPU (ver
[docs/BUILD_LINUX.md](docs/BUILD_LINUX.md#pruebas-automáticas-sin-ventana)).

## Qué hay en este repositorio

Aquí **no está el código fuente ni los datos del juego**. Solo están las
herramientas para recompilarlo:

```
scripts/     build-linux.sh, build-windows.ps1 y el commit fijo del original
tools/       convertir.py, estadisticas.py y utilidades de desarrollo
compat/      capa de compatibilidad DOS → SDL2
patches/     cambios manuales al código original (port.patch)
docs/        instrucciones, herramientas y bitácora del proceso
```

El código del juego se descarga del repositorio oficial al ejecutar el
script. Las carpetas `build/` y `dist/` se generan en cada máquina y están
excluidas de git.

## Autores

- Oscar Gabriel Rogelio Jiménez Hernández
- Roberto Joshua García Solis

## Créditos y licencia

- **PaybackTime 2** © 1994-1997 Niko Nevatie y Kari Luojus, liberado como
  dominio público: <https://github.com/nnevatie/paybacktime2>.
- La fuente 8x8 de `compat/font8x8.inc` es *font8x8* de Daniel Hepper, de
  dominio público. Sustituye a la fuente que el juego leía de la ROM de la
  VGA.
- El código del port se publica bajo la [Unlicense](LICENSE) (dominio
  público), igual que el juego original.

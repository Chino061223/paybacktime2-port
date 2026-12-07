# Compilar en Linux

Probado en **Debian 12 (bookworm)** y en Arch/CachyOS. Las
mismas instrucciones sirven para Ubuntu, Linux Mint, PikaOS (basado en Debian
sid; también lo probamos en un contenedor `debian:sid`) y otras distribuciones
basadas en Debian.

## 1. Instalar las dependencias

```sh
sudo apt update
sudo apt install git python3 fpc libsdl2-dev
```

| Paquete | Para qué |
|---|---|
| `git` | descargar el código original del juego y aplicar `patches/port.patch` |
| `python3` | ejecutar `tools/convertir.py` (solo usa la biblioteca estándar) |
| `fpc` | Free Pascal 3.2.x, el compilador compatible con Turbo Pascal 7 |
| `libsdl2-dev` | la biblioteca SDL2 (video, teclado, sonido) |

En otras distribuciones: `sudo pacman -S --needed git python fpc sdl2-compat` (Arch, CachyOS) o
`sudo dnf install git python3 fpc SDL2-devel` (Fedora).

## 2. Descargar este repositorio y compilar

```sh
git clone https://github.com/Chino061223/paybacktime2-port.git paybacktime2-port
cd paybacktime2-port
scripts/build-linux.sh
```

El script hace todo y muestra cada paso:

1. **Comprobando dependencias**: verifica `git`, `python3`, `fpc` y SDL2.
2. **Obteniendo el código original**: clona
   <https://github.com/nnevatie/paybacktime2> en `build/upstream`, en el
   commit fijado en `scripts/upstream.env`.
3. **Conversión automática**: `tools/convertir.py` genera `build/src` y
   muestra cuántas veces aplicó cada regla.
4. **Aplicando cambios manuales**: `git apply patches/port.patch`.
5. **Compilando con Free Pascal**: los 7 programas. Si alguno falla, el
   registro queda en `build/obj/<programa>.log`.
6. **Copiando los datos del juego**: gráficos, mapas, sonidos y equipos
   originales, en `dist/paybacktime2/`.

Toma menos de un minuto (sin contar la descarga). Para empezar desde cero:
`scripts/build-linux.sh --limpiar`.

## 3. Jugar

```sh
dist/paybacktime2/jugar.sh
```

La carpeta `dist/paybacktime2` es autocontenida: se puede copiar a cualquier
lugar. El juego guarda sus equipos y partidas dentro de ella, como en DOS.

## Verificar que el port conserva el código original

```sh
python3 tools/estadisticas.py            # tabla de líneas originales / modificadas
less build/src/3dgame.pas              # código final; los cambios llevan { PORT: ... }
git -C build/upstream log -1            # commit exacto del original
```

## Pruebas automáticas sin ventana

La capa de compatibilidad acepta variables de entorno para probar el juego sin
pantalla, simulando el teclado y guardando capturas:

```sh
cd dist/paybacktime2
PT2_HEADLESS=1 PT2_SHOTDIR=/tmp PT2_KEYS="wait:3000 shot:menu down enter wait:2000" \
PT2_KEYS_HIJO="wait:3000 shot:cuartel esc" ./paybacktime2
python3 ../../tools/ppm2png.py /tmp/menu.ppm /tmp/cuartel.ppm
```

| Variable | Efecto |
|---|---|
| `PT2_HEADLESS=1` | no abre ventana ni sonido; el programa termina al acabarse las teclas |
| `PT2_KEYS` | teclas simuladas: `enter esc up down left right space tab f1`… `y`, `wait:ms`, `shot:nombre`, `quit` |
| `PT2_KEYS_HIJO` | teclas para el programa que abre el menú (batalla, cuartel…) |
| `PT2_SHOTDIR` | carpeta de las capturas `shot:` |
| `PT2_DEBUG=1` | muestra en la terminal qué programas ejecuta el menú |

## Problemas frecuentes

| Mensaje | Solución |
|---|---|
| `falta 'fpc'` | `sudo apt install fpc` |
| `falta SDL2 para enlazar (libSDL2.so)` | `sudo apt install libsdl2-dev` (el paquete `libsdl2-2.0-0` solo no basta para compilar) |
| `patches/port.patch no se pudo aplicar` | `build/upstream` quedó en otro commit: `scripts/build-linux.sh --limpiar` |
| No hay sonido | revise que otra aplicación pueda reproducir audio; el juego sigue sin sonido si SDL2 no abre el dispositivo |
| Ventana muy pequeña / grande | la ventana se puede redimensionar; la imagen mantiene la proporción 4:3 |

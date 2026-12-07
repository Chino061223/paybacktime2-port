#!/usr/bin/env bash
# Compila el port de PaybackTime 2 en Linux.
#
#   1. Descarga el código original (dominio público) en el commit fijado en
#      scripts/upstream.env.
#   2. Lo convierte automáticamente con tools/convertir.py.
#   3. Aplica los cambios manuales de patches/port.patch.
#   4. Compila los 7 programas con Free Pascal + SDL2.
#   5. Arma dist/paybacktime2/ con los binarios y los datos del juego.
#
# Uso:  scripts/build-linux.sh            (compila todo)
#       scripts/build-linux.sh --limpiar  (borra build/ y dist/ antes)
#
# Dependencias (Debian / Ubuntu):
#   sudo apt install git python3 fpc libsdl2-dev
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ"
# shellcheck source=upstream.env
source scripts/upstream.env

BUILD="$RAIZ/build"
DIST="$RAIZ/dist/paybacktime2"

paso() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
falla() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

if [[ "${1:-}" == "--limpiar" ]]; then
    rm -rf "$BUILD" "$RAIZ/dist"
fi

paso "Comprobando dependencias"
for prog in git python3 fpc; do
    command -v "$prog" >/dev/null || falla "falta '$prog'. Instale: sudo apt install git python3 fpc libsdl2-dev"
done
hay_sdl=no
for f in /usr/lib/libSDL2.so /usr/lib64/libSDL2.so /usr/lib/*/libSDL2.so /usr/local/lib/libSDL2.so; do
    [[ -e "$f" ]] && hay_sdl=si
done
if [[ $hay_sdl == no ]]; then
    falla "falta SDL2 para enlazar (libSDL2.so). Instale: sudo apt install libsdl2-dev"
fi
echo "fpc $(fpc -iV), $(python3 --version), $(git --version)"

paso "Obteniendo el código original ($UPSTREAM_COMMIT)"
if [[ ! -d "$BUILD/upstream/.git" ]]; then
    mkdir -p "$BUILD"
    git clone --quiet "$UPSTREAM_URL" "$BUILD/upstream"
fi
git -C "$BUILD/upstream" fetch --quiet origin "$UPSTREAM_COMMIT" 2>/dev/null || true
git -C "$BUILD/upstream" -c advice.detachedHead=false checkout --quiet "$UPSTREAM_COMMIT"

paso "Conversión automática (tools/convertir.py)"
rm -rf "$BUILD/src"
python3 tools/convertir.py "$BUILD/upstream/src" "$BUILD/src"

paso "Aplicando cambios manuales (patches/port.patch)"
git apply --directory=build/src -p1 --whitespace=nowarn patches/port.patch \
    || falla "patches/port.patch no se pudo aplicar"

paso "Compilando con Free Pascal"
rm -rf "$BUILD/obj" && mkdir -p "$BUILD/obj" "$DIST"
# programa original -> nombre del ejecutable del port
PROGRAMAS=(
    "pt2:paybacktime2"        # menú principal (PT2.EXE)
    "3dgame:pt2-3dgame"       # la batalla (GAMEDATA\GAME1.DAT)
    "grouped:pt2-grouped"     # cuartel general / equipos (GAME2.DAT)
    "weaponed:pt2-weaponed"   # editor de armas (GAME3.DAT)
    "itemed:pt2-itemed"       # editor de objetos y armaduras (GAME4.DAT)
    "mapedit:pt2-mapedit"     # editor de mapas (GAME5.DAT)
    "setup:pt2-setup"         # configuración de sonido (SETUP.EXE)
)
for par in "${PROGRAMAS[@]}"; do
    fuente="${par%%:*}"; binario="${par##*:}"
    echo "  $fuente.pas -> $binario"
    ( cd "$BUILD/src" && fpc -Mtp -O1 -v0 -Fu"$RAIZ/compat" -Fi"$RAIZ/compat" \
          -FU"$BUILD/obj" -o"$DIST/$binario" "$fuente.pas" >"$BUILD/obj/$fuente.log" 2>&1 ) \
        || { tail -20 "$BUILD/obj/$fuente.log"; falla "no compiló $fuente.pas (log: build/obj/$fuente.log)"; }
done

paso "Copiando los datos del juego"
# Solo datos: los .EXE/.OBJ/.TPU de DOS del original no hacen falta.
( cd "$BUILD/upstream/data"
  for x in *; do
      case "${x^^}" in
          *.EXE|*.OBJ|*.TPU|*.BAT|LAUNCHER) ;;
          *) cp -r "$x" "$DIST/" ;;
      esac
  done )
cp "$RAIZ/docs/LEEME-dist.txt" "$DIST/LEEME.txt" 2>/dev/null || true
cat > "$DIST/jugar.sh" <<'EOF'
#!/bin/sh
# Ejecuta PaybackTime 2 desde su carpeta (el juego busca sus datos ahí).
cd "$(dirname "$0")" && exec ./paybacktime2 "$@"
EOF
chmod +x "$DIST/jugar.sh"

paso "Listo"
echo "Juego compilado en: $DIST"
echo "Para jugar:         $DIST/jugar.sh"

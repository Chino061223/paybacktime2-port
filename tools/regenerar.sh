#!/usr/bin/env bash
# Herramienta de desarrollo: vuelve a generar work/src desde el original
# (conversión automática + patches/port.patch) conservando el historial
# local para seguir editando.  Uso: tools/regenerar.sh
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/convertir.py work/upstream/src work/src.nuevo >/dev/null
cd work/src.nuevo
git init -q && git config user.name port-local && git config user.email port@localhost
git add -A && git commit -qm "conversión automática"
git apply --reject --whitespace=nowarn ../../patches/port.patch || echo "AVISO: hay fragmentos rechazados (*.rej)"
git add -A && git commit -qm "patches/port.patch"
cd ..
rm -rf src.viejo && mv src src.viejo && mv src.nuevo src
echo "work/src regenerado (la copia anterior quedó en work/src.viejo)"

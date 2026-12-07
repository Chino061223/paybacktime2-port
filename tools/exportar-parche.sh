#!/usr/bin/env bash
# Herramienta de desarrollo: guarda los cambios manuales de work/src
# (diferencia contra la conversión automática) en patches/port.patch.
set -euo pipefail
cd "$(dirname "$0")/../work/src"
base=$(git rev-list --max-parents=0 HEAD)
git add -A
git diff --cached "$base" > ../../patches/port.patch
echo "patches/port.patch: $(grep -c '^[-+][^-+]' ../../patches/port.patch) líneas cambiadas"

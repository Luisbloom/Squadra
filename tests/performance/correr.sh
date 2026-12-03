#!/usr/bin/env bash
# Lanza k6 con las claves del Supabase local, sin escribirlas en ningún fichero.
# Uso: ./correr.sh <nivel> <vus> [usuarios] [por_equipo]
set -euo pipefail
cd "$(dirname "$0")"
DEMO=../../.dart_tool/demo-local
eval "$(npx --no-install supabase status -o env --workdir "$DEMO" 2>/dev/null | grep -E '^(API_URL|ANON_KEY|JWT_SECRET)=')"
mkdir -p resultados
K6=$(command -v k6 || echo "/c/Program Files/k6/k6.exe")
"$K6" run --quiet ${DEPURAR:+-e DEPURAR=1} -e SUPABASE_URL="$API_URL" -e ANON_KEY="$ANON_KEY" -e JWT_SECRET="$JWT_SECRET" \
  -e NIVEL="$1" -e VUS="$2" -e USUARIOS="${3:-1000}" -e POR_EQUIPO="${4:-16}" ${DURACION:+-e DURACION="$DURACION"} \
  --summary-export "resultados/$1-$2.json" escenario.js

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
eval "$(npx --no-install supabase status -o env --workdir ../../.dart_tool/demo-local 2>/dev/null | grep -E '^(API_URL|ANON_KEY|JWT_SECRET)=')"
K6=$(command -v k6 || echo "/c/Program Files/k6/k6.exe")
"$K6" run --quiet -e SUPABASE_URL="$API_URL" -e ANON_KEY="$ANON_KEY" -e JWT_SECRET="$JWT_SECRET" \
  -e EQUIPO="${1:-1}" -e POR_EQUIPO="${2:-16}" -e RONDAS="${3:-5}" concurrencia.js

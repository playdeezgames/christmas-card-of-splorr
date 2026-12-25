#!/usr/bin/env bash
# Builds and serves the card at http://localhost:${PORT:-8000}/ (wasm needs http).
set -euo pipefail
cd "$(dirname "$0")/.."
tools/build.sh
exec python3 -m http.server "${PORT:-8000}" --bind 127.0.0.1 -d build/web

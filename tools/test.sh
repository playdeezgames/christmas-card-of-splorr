#!/usr/bin/env bash
# Native tests of the interpreter and the listing, then the real wasm build.
set -euo pipefail
cd "$(dirname "$0")/.."
ODIN="${ODIN:-odin}"
mkdir -p build
"$ODIN" test src/basic -collection:card=src -out:build/test -o:speed -vet-unused -vet-shadowing
tools/build.sh

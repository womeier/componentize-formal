#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
wc=$(realpath "${WASMCOMPONENTS:?set WASMCOMPONENTS to the built wasmcomponents checkout}")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
mkdir -p wit checks/artifacts/float proof
cp "$root/checks/backend/float/world.wit" wit/
cp "$root/checks/backend/float/impl.v" .
"${GENERATOR:-componentize-formal}" generate --wit wit --out-dir .
rocq compile interface.v
rocq compile impl.v
cp "$root/checks/veriffi/"{ArtifactBytes,UnaryShell}.v checks/
cp "$root/checks/veriffi/artifacts/float/negate.comp.wasm" checks/artifacts/float/
cp "$root/examples/float/proof/Negate.v" proof/
flags=(-Q "$wc/theories" wasmcomponents -Q checks Componentize.Checks -Q proof Componentize.Examples.float)
for file in checks/{ArtifactBytes,UnaryShell}.v proof/Negate.v; do
  rocq compile "${flags[@]}" "$file"
done
rocq check -silent "${flags[@]}" Componentize.Examples.float.Negate

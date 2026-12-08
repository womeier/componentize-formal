#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
wc=$(realpath "${WASMCOMPONENTS:?set WASMCOMPONENTS to the pinned wasmcomponents checkout}")
vf=$(realpath "${VERIFFI:?set VERIFFI to the VeriFFI Wasm checkout}")
examples=$(realpath ../../examples)
make -C "$wc" rocq
flags=(-Q "$wc/theories" wasmcomponents -Q "$vf/library" VeriFFI.library -Q "$vf/wasm" VeriFFI.wasm -Q . Componentize.Checks)
for ex in minus negb record plus1 plus2 variant; do
  flags+=(-Q "$examples/$ex/proof" "Componentize.Examples.$ex")
done
for file in "$vf"/library/{reification,target_contract}.v "$vf/wasm/Contracts.v" {ArtifactBytes,Boxing,UnaryShell,IndirectMemory,ContractLink,ReplaySteps,WordReplay,WordSummary}.v; do
  rocq compile "${flags[@]}" "$file"
done
# Generated source modules use the unqualified names interface and impl.
# Scope their load path to one source example at a time (plus2 imports plus1).
for ex in minus variant negb record plus1; do
  dir="$examples/$ex"
  (cd "$dir" && rocq compile interface.v && rocq compile impl.v)
  case $ex in
    minus) files=(minus/{Minus,MinusContract,MinusBinary,MinusProvider,MinusLink});;
    variant) files=(variant/AddByte);;
    negb) files=(negb/{Binary,Negation});;
    record) files=(record/{GrowBinary,GrowBackend,GrowRoundtrip,Grow});;
    plus1) files=(plus1/{Plus1Binary,Plus1Backend,Plus1Roundtrip,Plus1Contract,Plus1,Plus1Range}
                  plus2/{Plus2Contract,Plus2Linked,Plus2Shell,Plus2Memory,WordReplay,Plus2Success}
                  plus1/Plus1Budget);;
  esac
  libs=()
  for file in "${files[@]}"; do
    owner=${file%/*}; mod=${file#*/}
    rocq compile -Q "$dir" '' "${flags[@]}" "$examples/$owner/proof/$mod.v"
    libs+=("Componentize.Examples.$owner.$mod")
  done
  rocq check -silent -Q "$dir" '' "${flags[@]}" "${libs[@]}"
done

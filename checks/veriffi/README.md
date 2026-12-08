# VeriFFI Wasm target prototype

[`verified_component`](../../examples/negb/proof/Negation.v) proves that, for **every Boolean input on
a fresh instance**, the generated `negb` component's adapter and compiled
closure execute by WasmCert reduction to a pointer whose final memory contains
`ok (Impl.negb b)`. This is a terminating-run theorem. It covers the actual
table call and the generated result stores. Both branches are discharged by
certified evaluation; fuel 500 suffices. No foreign closure behavior is assumed.

[`Contracts.v`](https://github.com/womeier-bot/VeriFFI/blob/01933d7219eb4b13e8690bbe0ca34f0e449004fc/wasm/Contracts.v) instantiates VeriFFI's reified `ARG`/`RES`
signature with a Wasm representation. It lowers typed arguments and relates
raw returned values in the final store to the reflected Gallina function.
The shared `reified`, `args`, `result` and `reflect` definitions were factored
out of `library/meta.v`, allowing this target to build without the C heap model.

The proof parses **the committed component bytes**, checks the exact ordered
shell modulo custom sections, and instantiates the two parsed modules by
resolving the adapter's imports against backend exports. The shell's type-only
imports are taken at their declared types. Linking is specialized to this
shell; this is translation validation for one artifact, not a proof of the
compiler or adapter generator, repeated calls, or the upstream C target.

## Reproduce

The default `nix develop` shell includes the plugin via the repository-local
[`rocq-read-file` derivation](../../nix/rocq-read-file.nix). Build it separately
with `nix build .#rocq-read-file` from the repository root.

With Rocq 9.1.1, `rocq-read-file` (tested with 0.0.3), and the WasmCert dependencies of
[wasmcomponents at 58a8647](https://github.com/womeier-bot/wasmcomponents/tree/58a8647d1d4594effb7004ceb8d36c24e43ddd94):

```sh
VERIFFI=/path/to/VeriFFI WASMCOMPONENTS=/path/to/wasmcomponents bash checks/veriffi/check.sh
```

The proof reads `rocq-negb.comp.wasm` directly using `ReadFileBytes` and a declared
`Extra Dependency`. The script builds the proof and runs
the kernel checker. To independently regenerate the artifacts, use
[componentize-formal at 499326e](https://github.com/womeier/componentize-formal/tree/499326eb769131c9e905bdaa29fa09dddaf44d27)
and its pinned CertiRocq compiler:

```sh
gen=$(nix build .#componentize-formal --no-link --print-out-paths)
tmp=$(mktemp -d)
cp -r examples/negb/. "$tmp/"
"$gen/bin/componentize-formal" generate --config "$tmp/component.toml"
nix develop --command make -B -C "$tmp"
cmp "$tmp/rocq-negb.comp.wasm" checks/veriffi/artifacts/negb/rocq-negb.comp.wasm
```

`examples/negb/extraction.v` compiles the very `Impl.negb` used in the theorem.
The generated Makefile embeds that emitted backend and `adapter.wat` into
`component.wat`; the Wasm proof environment and compiler environment can use
different OCaml builds.

## Primitive integers

[`plus1_in_range_from_contract`](../../examples/plus1/proof/Plus1Contract.v) is the binary-independent
client theorem. Given the provider's VeriFFI `export_contract`, every `u64`
`n < 2^63` has a terminating call with the canonical result
`ok ((n+1) mod 2^63)`. `lift_plus1_contract` obtains that premise from a
compiled closure contract and a representation-preserving adapter. The deployed provider’s two-call contract is certified in
[`Plus1Budget.v`](../../examples/plus1/proof/Plus1Budget.v).

[`box_uint63`](Boxing.v) proves that, for every `Uint63.int`, storing its
`i64` payload in any in-bounds eight-byte box and loading it back returns
the original integer and preserves all memory outside the box. It uses
WasmCert's actual `store` and `load` and requires no alignment assumption.
Allocated box validity and the closure's behavior are separate obligations.

[`Plus1.v`](../../examples/plus1/proof/Plus1.v) checks a second generated component using
`Uint63.int -> Uint63.int` at source and `u64 -> result<u64,error>` at the
component boundary. The source addition theorem is universal. The compiled
closure and glue proofs cover inputs 0, 42, 2^32 and 2^63-1 (wrap to zero);
separate adapter proofs cover range rejection at 2^63 and 2^64-1. Unlike
the Boolean domain, these cases do not exhaust the valid input type.
[`compiled_plus1_range`](../../examples/plus1/proof/Plus1Range.v) covers **every** out-of-range `u64`
on a fresh instance. It follows the real adapter to the signed `i64.lt_s`
guard, proves that all high-bit words give the same branch, and certifies the
return through the error writer and final-memory ABI lift.

[`Plus1Roundtrip.v`](../../examples/plus1/proof/Plus1Roundtrip.v) computes both parses and proves the
embedded module AST equals that of the standalone CertiRocq output. It also
proves `parse(print(m)) = Some m` for this backend. The backend and component bytes are imported directly from their respective binary files.
Use `plus1` in place of `negb` in the regeneration commands above.

## Record argument and result

[`Grow.v`](../../examples/record/proof/Grow.v) checks `examples/record`'s `grow(span)`. The component
argument flattens to two i64s in field order; the generated adapter builds
a CertiRocq record and writes the returned fields at offsets 8 and 16 of
the 24-byte canonical result. The source theorem proves that `start` stays
fixed and `byte-length` increments modulo 2^63. Four fresh-instance compiled
calls cover swapped inputs, high words and wraparound; two error cases put
the first unrepresentable integer in each field separately. The artifact
directory is `artifacts/record` and the binary stem is `rocq-grow`.

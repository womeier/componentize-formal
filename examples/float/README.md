# Proving the generated `f64` negate component

[`compiled_negate`](proof/Negate.v) proves that a fresh call on `1.25`,
`+0`, `-0`, or `+∞` terminates with the canonical `ok` tag and the eight
result bytes of the [Rocq implementation](../../checks/backend/float/impl.v).
It parses the component bytes, checks the ordered shell, links the two core
modules, and derives a WasmCert reduction through the adapter and the
compiled `f64.neg`. The byte comparison distinguishes the two signed zeros.

Run `nix build .#checks.x86_64-linux.backend` to regenerate the component
and check it byte-for-byte against the artifact consumed by the proof.
To recheck the theorem, use the [proof environment](../../checks/veriffi/README.md#reproduce)
with `rocq-read-file`, a compatible built `wasmcomponents`, and the generator:

```sh
WASMCOMPONENTS=/path/to/wasmcomponents \
GENERATOR=/absolute/path/to/componentize-formal bash examples/float/check-proof.sh
```

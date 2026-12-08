# Calling `plus1` twice

Run `python3 build.py plus2.wasm` here with `wasm-tools` on PATH. The build
embeds the checked-in CertiRocq `plus1` component bytes unchanged and validates
the result. For example, `wasmtime run --invoke 'plus2(42)' plus2.wasm`
returns `ok(44)`.

The caller has its own one-page memory. Canonical lowering writes the first
answer there. On success the caller loads its payload and calls the same
provider again; on error it returns the first answer unchanged. No provider
pointer is used as a caller pointer.

[`plus2_from_contract`](proof/Plus2Contract.v) proves that a
two-call VeriFFI budget suffices: for every `n < 2^63`, the first successful
call leaves enough capacity for the second, whose result lifts to
`ok((n+2) mod 2^63)`. [`compiled_provider_budget`](../plus1/proof/Plus1Budget.v)
supplies this premise for the real `plus1` provider, even for two independently
chosen `Uint63` arguments. `deployed_two_call_trace` applies the client theorem.

[`Plus2Linked.v`](proof/Plus2Linked.v) reads the linked binary
and instantiates its four core modules with a fixture-specific implementation
of canonical lowering. `linked_wrap` checks the two successful calls at
`2^63-1`; `linked_out_of_range` covers every `2^63 <= n < 2^64`.
[`compiled_plus2_u64`](proof/Plus2Success.v) proves existence of
a WasmCert reduction to the specified result in caller memory for **every**
`u64` on a fresh instance. Its in-range branch uses the linked export contract.
The artifact certificate replays both invocations, including the loads and
stores in the lower and the caller, with arbitrary words and eight-byte
payloads. `WordReplay.v` proves replay sound for WasmCert steps; arithmetic
uses CertiRocq's `uint63_add_i64_add`. `Plus2Memory.v` also proves the transfer
from an arbitrary represented `ok` to an in-bounds caller return area.
`Plus2Shell.v` checks the ordered declarations and identity of the nested
provider. The proof uses the fixture-specific linker and the declared type
imports, not a general component instantiation theorem.

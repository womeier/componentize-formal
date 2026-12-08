(** Convert the primitive array read at build time to WasmCert's byte list. *)
From Stdlib Require Import List PArray Uint63 ZArith.
From Wasm Require Import bytes.
Definition wasm_bytes (a : PArray.array Byte.byte) : list byte :=
  map (fun i => compcert_byte_of_byte (PArray.get a (Uint63.of_Z (Z.of_nat i))))
      (seq 0 (Z.to_nat (Uint63.to_Z (PArray.length a)))).

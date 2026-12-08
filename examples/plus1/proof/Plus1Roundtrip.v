(** Translation validation of the backend's binary boundary. The original
    compiler output need not be byte-identical after wasm-tools print/parse. *)
From Wasm Require Import bytes binary_format_parser binary_format_printer.
From wasmcomponents Require Import component_binary_parser component_ast.
From Componentize.Checks Require Import UnaryShell.
From Componentize.Examples.plus1 Require Import Plus1Binary Plus1Backend.
From Stdlib Require Import List.
Import ListNotations.

Theorem embedded_backend_roundtrip :
  match run_parse_module (map byte_of_compcert_byte Plus1Backend.certirocq_bytes),
        run_parse_component Plus1Binary.certirocq_bytes with
  | Some original, inl (Build_component ds) =>
    match modules ds with
    | [embedded; _] =>
      original = embedded /\ run_parse_module (binary_of_module original) = Some original
    | _ => False end
  | _,_ => False end.
Proof. vm_compute. split; reflexivity. Qed.

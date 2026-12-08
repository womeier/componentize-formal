From ReadFile Require Import ReadFile.
From Stdlib Require Import List String NArith.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host component_ast component_binary_parser.
From Componentize.Checks Require Import ArtifactBytes UnaryShell.
From Componentize.Checks.artifacts.minus Extra Dependency "rocq-minus.comp.wasm" as artifact.
ReadFileBytes artifact As raw.
Import ListNotations.
Open Scope string_scope.
Definition parsed := run_parse_component (wasm_bytes raw).
Definition ready := match parsed with inl (Build_component ds) => match modules ds with
 | [backend;adapter] => link "minus" backend adapter | _ => None end | _ => None end.
Theorem ordered_minus : match parsed with inl (Build_component ds) => match modules ds with
 | [b;a] => ordered ds = scalar_shell "minus" [("a",CVU64);("b",CVU64)] CVU64 b a | _ => False end | _ => False end.
Proof. vm_compute; reflexivity. Qed.
Definition entry s f x y := proj1_sig (interp_cfg_of_wasm (s,(empty_frame,
 [v_to_e (VAL_num (VAL_int64 x)); v_to_e (VAL_num (VAL_int64 y));AI_invoke f]))).

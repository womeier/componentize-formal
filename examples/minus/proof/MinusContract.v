From Stdlib Require Import Uint63 NArith ZArith Lia List.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
Require Import impl.
Import ListNotations.
Definition iw x := Wasm_int.Int64.repr (Uint63.to_Z x).
Definition rep m : wasm_rep Uint63.int :=
 {| lower_argument := fun x => VAL_num (VAL_int64 (iw x));
    ok_rep := fun st raw x => result_representation st m BAnswer raw (OkU64 (Z.to_N (Uint63.to_Z x))) |}.
Definition minus_sig m := @ARG _ _ (rep m) (fun _ => @ARG _ _ (rep m) (fun _ => @RES _ _ (rep m))).
Definition minus_model m : reflect (minus_sig m).
Proof. intros [a [b []]]. exact (Impl.minus a b). Defined.
Definition arg n := VAL_num (VAL_int64 (Wasm_int.Int64.repr (Z.of_N n))).
Theorem minus_from_contract m runs : export_contract (minus_sig m) (minus_model m) runs ->
 forall a b, (a < 2^63)%N -> (b < 2^63)%N -> exists st raw,
 runs [arg a;arg b] st raw /\ result_representation st m BAnswer raw
   (OkU64 (Z.to_N ((Z.of_N a - Z.of_N b) mod 2^63))).
Proof.
 intros C a b A B. set (src := fun n => Uint63.of_Z (Z.of_N n)).
 assert (H : forall n, (n < 2^63)%N -> Uint63.to_Z (src n) = Z.of_N n).
 { intros n R. unfold src;rewrite Uint63.of_Z_spec. apply Z.mod_small. change (0 <= Z.of_N n < 2^63)%Z;lia. }
 destruct (C (existT _ (src a) (existT _ (src b) tt))) as (st & raw & E & V).
 exists st,raw. change (runs [VAL_num (VAL_int64 (iw (src a)));VAL_num (VAL_int64 (iw (src b)))] st raw) in E.
 unfold iw in E. rewrite (H a A),(H b B) in E. split;[exact E|].
 change (result_representation st m BAnswer raw (OkU64 (Z.to_N (Uint63.to_Z (Impl.minus (src a) (src b)))))) in V.
 unfold Impl.minus in V. now rewrite Uint63.sub_spec,(H a A),(H b B) in V.
Qed.

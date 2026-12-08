(** Translation validation for the generated [negate] component. The
    expected payload comes from the same Gallina function as extraction. *)
From ReadFile Require Import ReadFile.
From Stdlib Require Import List String NArith ZArith PrimFloat.
From Flocq Require Import IEEE754.PrimFloat IEEE754.Bits.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import component_binary_parser component_ast
  stateful_host stateful_execution.
From Componentize.Checks Require Import ArtifactBytes UnaryShell.
Require Import impl.
From Componentize.Checks.artifacts.float Extra Dependency "negate.comp.wasm" as artifact.
ReadFileBytes artifact As raw.

Import ListNotations.
Open Scope string_scope.
Open Scope N_scope.
Definition parsed := run_parse_component (wasm_bytes raw).
Definition ready := match parsed with
  | inl (Build_component ds) => match modules ds with
    | [b;a] => link "negate" b a | _ => None end
  | _ => None end.
Definition binary64 x := Binary.BSN2B _ _ Bits.default_nan_pl64 (PrimFloat.Prim2B x).
Definition entry x f :=
  [v_to_e (VAL_num (VAL_float64 (binary64 x))); AI_invoke f].

(** Canonical ABI result<f64,error>: ok tag at byte zero, eight payload
    bytes at offset eight. Padding is not observable. *)
Definition ok_bytes s m vs :=
  match vs with [VAL_num (VAL_int32 ret)] =>
    let? mem := lookup_N (s_mems s) m in
    let p := Z.to_N (Wasm_int.Int32.unsigned ret) in
    let? tag := read_bytes mem p 1 in
    match tag with [t] => if Z.eqb (Integers.Byte.unsigned t) 0
      then read_bytes mem (p+8) 8 else None | _ => None end
  | _ => None end.
Definition expected x := serialise_num (VAL_float64 (binary64 (Impl.negate x))).
Definition observe m cfg :=
  let? (st,_,vs) := checked_run 500 tt cfg 0 in ok_bytes st m vs.
Definition check x :=
  let? (s,m,f) := ready in
  observe m (proj1_sig (interp_cfg_of_wasm (s,(empty_frame,entry x f)))).

Definition verified_call x :=
  exists ds b a s m f st fr vs,
    parsed = inl (Build_component ds) /\
    ordered ds = unary_shell "negate" "x" CVF64 b a /\
    link "negate" b a = Some (s,m,f) /\
    reduce_trans (tt,s,empty_frame,entry x f) (tt,st,fr,v_to_e_list vs) /\
    ok_bytes st m vs = Some (expected x).

Lemma shape : match parsed with inl (Build_component ds) =>
  match modules ds with [b;a] => ordered ds = unary_shell "negate" "x" CVF64 b a
  | _ => False end | _ => False end.
Proof. vm_compute; reflexivity. Qed.

Local Opaque parsed checked_run link.
Lemma transfer x : check x = Some (expected x) -> verified_call x.
Proof.
  pose proof shape as S. unfold check, ready.
  destruct parsed as [[ds]|msg] eqn:P; try contradiction.
  destruct (modules ds) as [|b [|a [|rest more]]] eqn:M; try contradiction.
  destruct (link "negate" b a) as [[[s m] f]|] eqn:L; [|discriminate].
  cbn [obind]. unfold observe.
  destruct (checked_run _ _ _ _) as [[[st fr] vs]|] eqn:R; [|discriminate].
  intro H. exists ds,b,a,s,m,f,st,fr,vs. repeat split; try assumption.
  eapply checked_run_sound; [exact (proj1 (proj2_sig (interp_cfg_of_wasm _)))|exact R].
Qed.

(** Compare bytes, so in particular +0 and -0 are distinguished. *)
Theorem compiled_negate x :
  In x [1.25%float; PrimFloat.zero; PrimFloat.neg_zero; PrimFloat.infinity] ->
  verified_call x.
Proof.
  intros [<-|[<-|[<-|[<-|[]]]]]; apply transfer; vm_compute; reflexivity.
Qed.

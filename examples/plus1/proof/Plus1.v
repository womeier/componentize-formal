(** Translation validation for the primitive-int increment fixture. *)
From Stdlib Require Import List String NArith ZArith Uint63.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import component_binary_parser component_ast
  stateful_host stateful_execution.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Checks Require Import UnaryShell.
From Componentize.Examples.plus1 Require Import Plus1Binary Plus1Contract.
Require Import impl.
Import ListNotations.
Open Scope string_scope.
Open Scope N_scope.

Definition unsigned := unsigned63.
Definition arg := component_word.
Definition descr := plus1_sig.
Definition source := plus1_model.

Definition ready :=
  match run_parse_component certirocq_bytes with inl (Build_component ds) =>
    match modules ds with [backend;adapter] => link "plus1" backend adapter | _ => None end
  | _ => None end.
Definition instructions argv f := (v_to_e_list argv ++ [AI_invoke f])%list.
Definition run_at fuel m cfg :=
  let? (st,_,vs) := checked_run fuel tt cfg 0 in lift_result BAnswer st m vs.
Definition check n :=
  let? (s,m,f) := ready in run_at 500 m
    (proj1_sig (interp_cfg_of_wasm (s,(empty_frame,instructions [arg n] f)))).

Lemma run_at_sound fuel m cfg s es answer :
  ctx_to_cfg cfg = Some (s,(empty_frame,es)) -> run_at fuel m cfg = Some answer ->
  exists st vs fr, reduce_trans (tt,s,empty_frame,es) (tt,st,fr,v_to_e_list vs) /\
    result_representation st m BAnswer vs answer.
Proof.
  intros K. unfold run_at. destruct (checked_run fuel tt cfg 0) as [[[st fr] vs]|] eqn:C;
    cbn [obind]; try discriminate. intro H. exists st,vs,fr.
  split; [eapply checked_run_sound; eassumption|now apply lift_result_correct].
Qed.

Definition verified_call argv answer :=
  exists ds backend adapter s m f st vs fr,
    run_parse_component certirocq_bytes = inl (Build_component ds) /\
    ordered ds = unary_shell "plus1" "val" CVU64 backend adapter /\
    link "plus1" backend adapter = Some (s,m,f) /\
    reduce_trans (tt,s,empty_frame,instructions argv f) (tt,st,fr,v_to_e_list vs) /\
    result_representation st m BAnswer vs answer.

Local Opaque checked_run run_parse_component instantiate_stateful link run_at.
Lemma transfer n answer : check n = Some answer -> verified_call [arg n] answer.
Proof.
  assert (Shape : match run_parse_component certirocq_bytes with
    | inl (Build_component ds) => match modules ds with
      | [b;a] => ordered ds = unary_shell "plus1" "val" CVU64 b a | _ => False end
    | _ => False end) by (vm_compute; reflexivity).
  unfold check,ready. destruct (run_parse_component _) as [[ds]|msg] eqn:P; try contradiction.
  destruct (modules ds) as [|b [|a [|rest more]]] eqn:M; try contradiction.
  destruct (link "plus1" b a) as [[[s m] f]|] eqn:L; cbn [obind]; [|discriminate].
  intro H. apply (run_at_sound _ _ _ _ _ _ (proj1 (proj2_sig (interp_cfg_of_wasm _)))) in H.
  destruct H as (st & vs & fr & S & R).
  exists ds,b,a,s,m,f,st,vs,fr. repeat split; assumption.
Qed.

Theorem plus1_source_modulo x :
  Uint63.to_Z (Impl.plus1 x) = ((Uint63.to_Z x + 1) mod 2^63)%Z.
Proof. apply Uint63.add_spec. Qed.

(** Ordinary, wider-than-i32, and wraparound paths through the real closure. *)
Theorem compiled_plus1 x :
  In x [0%uint63; 42%uint63; (Uint63.of_Z (2^32)); Uint63.max_int] ->
  verified_call (flat_arguments (descr 0) (existT _ x tt))
    (OkU64 (unsigned (source 0 (existT _ x tt)))).
Proof.
  intros [<-|[<-|[<-|[<-|[]]]]]; apply transfer; vm_compute; reflexivity.
Qed.

Theorem adapter_range_cases n :
  In n [2^63;2^64-1] ->
  verified_call [arg n] OutOfRange.
Proof. intros [<-|[<-|[]]]; apply transfer; vm_compute; reflexivity. Qed.

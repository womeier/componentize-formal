(** Fresh invocation of the generated component, with its WIT error type
    imports satisfied by the declared enum. Custom sections have no effect. *)
From Stdlib Require Import List String NArith ZArith.
From compcert Require Import Integers.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import component_binary_parser component_ast
  stateful_host stateful_execution.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Examples.negb Require Import Binary.
From Componentize.Checks Require Import UnaryShell.
Require Import impl.
Import ListNotations.
Open Scope string_scope.
Open Scope N_scope.

Definition shell := unary_shell "negb" "b" CVBool.
Definition link := UnaryShell.link "negb".
Definition bool_arg (b : bool) := VAL_num (VAL_int32 (Wasm_int.Int32.repr (if b then 1 else 0))).
Definition instrs b f := (v_to_e_list [bool_arg b] ++ [AI_invoke f])%list.
Definition reduces argv s f st vs :=
  exists fr, reduce_trans (tt,s,empty_frame,(v_to_e_list argv ++ [AI_invoke f])%list)
                          (tt,st,fr,v_to_e_list vs).
Definition area s m vs :=
  match vs with [VAL_num (VAL_int32 i)] =>
    let? mem := lookup_N (s_mems s) m in
    read_bytes mem (Z.to_N (Wasm_int.Int32.unsigned i)) 2
  | _ => None end.

(** [result<bool,error>] has tag and payload at offsets 0,1. Any nonzero
    payload lifts to true. The postcondition requires the ok branch. *)
Definition rep m : wasm_rep bool :=
  {| lower_argument := bool_arg;
     ok_rep := fun s vs b => exists tag v, area s m vs = Some [tag;v] /\
       Byte.unsigned tag = 0%Z /\ negb (Z.eqb (Byte.unsigned v) 0) = b |}.
Definition descr m := @ARG wasm_rep bool (rep m) (fun _ => @RES wasm_rep bool (rep m)).
Definition source m : reflect (descr m).
Proof. intros [b []]. exact (Impl.negb b). Defined.

Definition ready :=
  match run_parse_component certirocq_bytes with inl (Build_component ds) =>
    match modules ds with [backend;adapter] => link backend adapter | _ => None end
  | _ => None end.
Definition decode s m vs :=
  let? bs := area s m vs in
  match bs with [tag;v] => if Z.eqb (Byte.unsigned tag) 0
    then Some (negb (Z.eqb (Byte.unsigned v) 0)) else None | _ => None end.
Definition check_raw fuel m cfg :=
  let? (st,_,vs) := checked_run fuel tt cfg 0 in decode st m vs.
Definition check_call b :=
  let? (s,m,f) := ready in check_raw 500 m
    (proj1_sig (interp_cfg_of_wasm (s,(empty_frame,instrs b f)))).
Lemma check_raw_sound fuel m cfg s es answer :
  ctx_to_cfg cfg = Some (s,(empty_frame,es)) -> check_raw fuel m cfg = Some answer ->
  exists st vs fr, reduce_trans (tt,s,empty_frame,es) (tt,st,fr,v_to_e_list vs) /\
    ok_rep bool (rep m) st vs answer.
Proof.
  intros K. unfold check_raw. destruct (checked_run fuel tt cfg 0) as [[[st fr] vs]|] eqn:C;
    cbn [obind]; try discriminate. unfold decode.
  destruct (area st m vs) as [[|tag [|v [|extra more]]]|] eqn:A; cbn [obind]; try discriminate.
  destruct (Z.eqb (Byte.unsigned tag) 0) eqn:T; intro H; inversion H; subst.
  exists st,vs,fr. split; [eapply checked_run_sound; eassumption|].
  exists tag,v. split; [exact A|]. split; [now apply Z.eqb_eq|reflexivity].
Qed.
Lemma checked_all b : check_call b = Some (Impl.negb b).
Proof. destruct b; vm_compute; reflexivity. Qed.

Local Opaque checked_run run_parse_component instantiate_stateful.
Theorem verified_component :
  exists ds backend adapter s m f,
    run_parse_component certirocq_bytes = inl (Build_component ds) /\
    ordered ds = shell backend adapter /\
    link backend adapter = Some (s,m,f) /\
    export_contract (descr m) (source m)
      (fun argv st vs => reduces argv s f st vs).
Proof.
  assert (W : exists ds backend adapter s m f,
    run_parse_component certirocq_bytes = inl (Build_component ds) /\
    ordered ds = shell backend adapter /\ modules ds = [backend;adapter] /\
    link backend adapter = Some (s,m,f)).
  { assert (Shape : match run_parse_component certirocq_bytes with
      | inl (Build_component ds) => match modules ds with
        | [b;a] => ordered ds = shell b a | _ => False end
      | _ => False end) by (vm_compute; reflexivity).
    pose proof (checked_all true) as R. unfold check_call,ready in R.
    destruct (run_parse_component _) as [[ds]|msg] eqn:P; try contradiction.
    destruct (modules ds) as [|b [|a [|other rest]]] eqn:M; try contradiction.
    destruct (link b a) as [[[s m] f]|] eqn:L; [|discriminate].
    exists ds,b,a,s,m,f. auto. }
  destruct W as (ds & backend & adapter & s & m & f & P & S & M & L).
  exists ds,backend,adapter,s,m,f. split; [exact P|]. split; [exact S|].
  split; [exact L|]. intros [b []]. pose proof (checked_all b) as H.
  unfold check_call,ready in H. rewrite P,M,L in H. cbn [obind] in H.
  apply (check_raw_sound _ _ _ _ _ _ (proj1 (proj2_sig (interp_cfg_of_wasm _)))) in H.
  destruct H as (st & vs & fr & S' & R). exists st,vs. split; [exists fr; exact S'|exact R].
Qed.

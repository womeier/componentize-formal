(** Evidence about the core modules extracted from the concrete linked fixture.
    Link canonical lowering with single-memory helpers, as in certirocq_caller. *)
From Stdlib Require Import List String NArith ZArith.
From ReadFile Require Import ReadFile.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import component_binary_parser component_ast stateful_host stateful_execution.
From wasmcomponents.examples Require Import certirocq_caller indirect_abi_semantics.
From Componentize.Checks Require Import ArtifactBytes UnaryShell.
From Componentize.Examples.plus1 Require Import Plus1 Plus1Contract.
From Componentize.Checks.artifacts.plus2 Extra Dependency "plus2.wasm" as artifact.
ReadFileBytes artifact As raw.
Import ListNotations.
Open Scope N_scope.
Open Scope string_scope.

(** The unary lower consumes (val, destination pointer). Reads use the
    provider memory only; stores use the caller memory only. *)
Definition lower_unary s addr src dst :=
  let first := N.of_nat (List.length (s_funcs s)) in
  let payload := LayoutABI.result_payload in
  let byte_at off := BI_load T_i32 (Some (Tp_i8,SX_U)) (Build_memarg off 0) in
  let reader t op := ctor_native (Tf [i32t] [t]) [] src [] [BI_local_get 0;op] in
  let store_byte off := BI_store T_i32 (Some Tp_i8) (Build_memarg off 0) in
  let lower := ctor_native (Tf [i64t;i32t] []) [addr;first;first+1;first+2] dst [i32t;i32t]
    [BI_local_get 0; BI_call 0; BI_local_set 2;
     BI_local_get 1; BI_local_get 2; BI_call 1; BI_local_tee 3; store_byte 0;
     BI_local_get 3; BI_if (BT_valtype None)
       [BI_local_get 1; BI_local_get 2; BI_call 2; store_byte payload]
       [BI_local_get 1; BI_local_get 2; BI_call 3; BI_store T_i64 None (Build_memarg payload 3)]] in
  (append_native s [reader i32t (byte_at 0); reader i32t (byte_at payload);
                    reader i64t (BI_load T_i64 None (Build_memarg payload 3)); lower], first+3).

Definition linked :=
  match run_parse_component (wasm_bytes raw) with
  | inl (Build_component ds) => match nested_components ds with
    | [p;c] => match modules p, modules c with
      | [backend;adapter], [storage;client] =>
        let? (s,src,addr) := link "plus1" backend adapter in
        let? (s1,f) := instantiate_stateful 100 s storage [] in
        match frame_name f "memory" with Some (EV_mem dst) =>
          if N.eqb src dst then None else
          let '(s2,low) := lower_unary s1 addr src dst in
          let? (s3,fc) := instantiate_stateful 100 s2 client [EV_mem dst;EV_func low] in
          match frame_name fc "run" with Some (EV_func run) => Some (s3,dst,run) | _ => None end
        | _ => None end
      | _,_ => None end
    | _ => None end
  | _ => None end.

Definition eval n := let? (s,m,f) := linked in run_at 506 m
    (proj1_sig (interp_cfg_of_wasm (s,(empty_frame,instructions [component_word n] f)))).

Theorem linked_case_sound n answer : eval n = Some answer ->
  exists s m f st vs fr, linked = Some (s,m,f) /\
    reduce_trans (tt,s,empty_frame,instructions [component_word n] f)
                 (tt,st,fr,v_to_e_list vs) /\ result_representation st m BAnswer vs answer.
Proof.
  unfold eval. destruct linked as [[[s m] f]|] eqn:L; [|discriminate].
  intro H. apply (run_at_sound _ _ _ _ _ _ (proj1 (proj2_sig (interp_cfg_of_wasm _)))) in H.
  destruct H as (st & vs & fr & H). exists s,m,f,st,vs,fr. split; [reflexivity|exact H].
Qed.

Theorem linked_wrap : eval (2^63-1) = Some (OkU64 1).
Proof. vm_compute. reflexivity. Qed.
Theorem linked_first_error : eval (2^63) = Some OutOfRange.
Proof. vm_compute. reflexivity. Qed.

From Componentize.Examples.plus1 Require Import Plus1Range.
Definition start s f i := proj1_sig (interp_cfg_of_wasm
  (s,(empty_frame,instructions [VAL_num (VAL_int64 i)] f))).
Definition at_step k i := let? (s,m,f) := linked in advance k (start s f i,0).
Lemma linked_guard i : option_map focus (at_step 27 i) = Some cmp /\
  option_map args2 (at_step 27 i) = Some [arg 0;VAL_num (VAL_int64 i)].
Proof. split; vm_compute; reflexivity. Qed.
Definition replay_error i := let? (_,m,_) := linked in let? cd := at_step 27 i in
  suffix m (set_operand cd).
Lemma replay_error_returns i : replay_error i = Some OutOfRange.
Proof. vm_compute; reflexivity. Qed.
Local Opaque linked checked_run advance run_at.
Theorem linked_out_of_range n : 2^63 <= n < 2^64 -> eval n = Some OutOfRange.
Proof.
 intro H. set (i := Wasm_int.Int64.repr (Z.of_N n)).
 destruct (linked_guard i) as [F A]. pose proof (replay_error_returns i) as R.
 unfold replay_error in R. unfold at_step in F,A,R. unfold eval.
 destruct linked as [[[s m] f]|] eqn:J; [|discriminate R]. cbn [obind] in F,A,R |- *.
 destruct (advance 27 (start s f i,0)) as [cd|] eqn:E; [|discriminate F].
 cbn [obind option_map] in F,A,R. injection A as A. injection F as F.
 change ((let? (st,_,vs) := checked_run (27+479) tt (start s f i) 0 in lift_result BAnswer st m vs) = Some OutOfRange).
 pose proof (advance_run 27 479 (start s f i,0) cd E) as K. cbn [fst snd] in K. rewrite K.
 destruct cd as [next d]. change (suffix m (next,d) = Some OutOfRange).
 rewrite (suffix_same _ _ _ F A (high_bit_negative n H)). exact R.
Qed.

(** Universal range failure of the generated plus1 adapter. After 21 certified
    steps the next instruction compares the argument with zero (signed i64).
    Replace only that comparison operand, leaving locals and memory intact.
    For any high-bit word this leaves the next configuration unchanged. *)
From Stdlib Require Import NArith List ZArith Lia.
From compcert Require Import Coqlib.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host stateful_execution return_step.
From Componentize.Examples.plus1 Require Import Plus1.
Import ListNotations.
Open Scope N_scope.
From Componentize.Checks Require Export ReplaySteps.
Definition pre n := let? (s,m,f) := ready in advance 21 (proj1_sig (interp_cfg_of_wasm (s,(empty_frame,instructions [VAL_num (VAL_int64 n)] f))),0).
Definition cmp := Some (AI_basic (BI_relop T_i64 (Relop_i (ROI_lt SX_S)))).
Definition focus cd := let '(cfg,d) := cd : cfg_tuple_ctx * N in snd cfg.
Definition args2 cd := let '(cfg,d) := cd : cfg_tuple_ctx * N in firstn 2 (fst (snd (fst cfg))).
Lemma shape n : option_map focus (pre n) = Some cmp /\ option_map args2 (pre n) = Some [arg 0;VAL_num (VAL_int64 n)].
Proof. split; vm_compute; reflexivity. Qed.
Definition isneg i := Wasm_int.Int64.lt i Wasm_int.Int64.zero.
Definition negword := Wasm_int.Int64.repr (2^63).
(** Reference operand: the least signed i64. *)
Definition set_operand (cd : cfg_tuple_ctx*N) : cfg_tuple_ctx*N :=
 let '(s,stack,(vs,es),oe,d) := cd in
 ((s,stack,(arg 0::VAL_num (VAL_int64 negword)::skipn 2 vs,es),oe),d).
Definition suffix m cd := let '(cfg,d) := cd : cfg_tuple_ctx*N in
 let? (st,_,vs) := checked_run 479 tt cfg d in lift_result BAnswer st m vs.
Definition rerun i := let? (_,m,_) := ready in let? cd := pre i in suffix m (set_operand cd).
Lemma error_path i : rerun i = Some OutOfRange.
Proof. vm_compute; reflexivity. Qed.
Lemma suffix_same m cd i : focus cd = cmp -> args2 cd = [arg 0;VAL_num (VAL_int64 i)] ->
 isneg i = true -> suffix m cd = suffix m (set_operand cd).
Proof.
 destruct cd as [[[[s stk] [vs es]] oe] d]. cbn [focus snd]. intros ->.
 destruct vs as [|v [|w rest]]; cbn [args2 fst snd firstn]; try discriminate.
 intros E Hi. inversion E; subst.
 destruct stk as [|[[fv fk ff fe] labels] stack]; [reflexivity|].
 change ((let? (st,_,vs) := (match run_step_cfg_ctx_reform (s,(Build_frame_ctx fv fk ff fe,labels)::stack, (VAL_num (VAL_int32 (wasm_bool (isneg i)))::rest, es),None) with Some next => checked_run 478 tt next d | None => None end) in lift_result BAnswer st m vs) = suffix m (set_operand ((s,(Build_frame_ctx fv fk ff fe,labels)::stack,(arg 0::VAL_num (VAL_int64 i)::rest,es),cmp),d))).
 now rewrite Hi.
Qed.
Lemma high_bit_negative n : 2^63 <= n < 2^64 ->
 isneg (Wasm_int.Int64.repr (Z.of_N n)) = true.
Proof.
 intros H. unfold isneg,Wasm_int.Int64.lt.
 change ((if zlt (Wasm_int.Int64.signed (Wasm_int.Int64.repr (Z.of_N n))) 0 then true else false) = true).
 unfold Wasm_int.Int64.signed. rewrite Wasm_int.Int64.unsigned_repr by (change (0 <= Z.of_N n <= 2^64-1)%Z; lia).
 change ((if zlt (if zlt (Z.of_N n) (2^63) then Z.of_N n else (Z.of_N n - 2^64)%Z) 0 then true else false) = true).
 repeat destruct zlt; try reflexivity; lia.
Qed.
Local Opaque ready checked_run advance tick run_at.
Theorem compiled_plus1_range n : 2^63 <= n < 2^64 ->
 verified_call [arg n] OutOfRange.
Proof.
 intro H. apply transfer. set (i := Wasm_int.Int64.repr (Z.of_N n)).
 destruct (shape i) as [F A]. pose proof (error_path i) as R.
 unfold rerun in R. unfold pre in F,A,R. unfold check.
 destruct ready as [[[s m] f]|] eqn:J; [|discriminate R]. cbn [obind] in F,A,R |- *.
 set (cfg := proj1_sig (interp_cfg_of_wasm (s,(empty_frame,instructions [VAL_num (VAL_int64 i)] f)))) in *.
 destruct (advance 21 (cfg,0)) as [cd|] eqn:E; [|discriminate F]. cbn [obind option_map] in F,A,R.
 injection A as A. injection F as F.
 change ((let? (st,_,vs) := checked_run (21+479) tt cfg 0 in lift_result BAnswer st m vs) = Some OutOfRange).
 pose proof (advance_run 21 479 (cfg,0) cd E) as K. cbn [fst snd] in K. rewrite K.
 destruct cd as [next d]. change (suffix m (next,d) = Some OutOfRange).
 rewrite (suffix_same _ _ _ F A (high_bit_negative n H)). exact R.
Qed.

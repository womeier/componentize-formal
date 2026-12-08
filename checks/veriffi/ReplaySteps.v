From Stdlib Require Import NArith List ZArith Lia.
From compcert Require Import Coqlib.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host stateful_execution return_step.
Open Scope N_scope.
Definition tick (cd : cfg_tuple_ctx * N) := let '(cfg,d) := cd in
 match checked_core_step tt cfg d with
 | RSC_normal _ next depth _ _ => let? cfg' := run_step_cfg_ctx_reform next in Some (cfg',depth)
 | _ => None end.
Fixpoint advance k cd := match k with O => Some cd | S k => let? cd' := tick cd in advance k cd' end.
Lemma advance_run k fuel cd cd' : advance k cd = Some cd' ->
 checked_run (k+fuel)%nat tt (fst cd) (snd cd) = checked_run fuel tt (fst cd') (snd cd').
Proof.
 revert cd. induction k as [|k IH]; intros [cfg d]; simpl fst; simpl snd.
 - cbn [advance Nat.add]. intro E. inversion E. reflexivity.
 - cbn [advance tick Nat.add checked_run]. destruct (checked_core_step tt cfg d) as [h next depth S V| | | |]; try discriminate.
   destruct (run_step_cfg_ctx_reform next) eqn:E; cbn [obind]; try discriminate.
   destruct h. apply (IH (_,depth)).
Qed.

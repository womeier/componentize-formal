From Stdlib Require Import List NArith Lia.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Examples.plus1 Require Import Plus1Contract.
Import ListNotations.
Open Scope N_scope.

Section Client.
Variable mem : N.
Variable runs : store_record -> list value -> store_record -> list value -> Prop.
Variable ready : nat -> store_record -> Prop.
(** One unit of remaining capacity is consumed by a successful call. *)
Hypothesis provider : forall k s, ready (S k) s ->
  export_contract (plus1_sig mem) (plus1_model mem)
    (fun args t raw => runs s args t raw /\ ready k t).

Definition call s n t answer := exists raw,
  runs s [component_word n] t raw /\ lift_result BAnswer t mem raw = Some answer.

Theorem plus2_from_contract s n : ready 2%nat s -> n < 2^63 ->
  exists mid v final, call s n mid (OkU64 v) /\
    call mid v final (OkU64 ((n+2) mod 2^63)) /\ ready 0%nat final.
Proof.
  intros R H. destruct (plus1_in_range_from_contract _ _ (provider _ _ R) n H)
    as (mid & raw & [E R'] & V).
  set (v := (n+1) mod 2^63) in *.
  assert (Hv : v < 2^63) by (apply N.mod_lt; discriminate).
  destruct (plus1_in_range_from_contract _ _ (provider _ _ R') v Hv)
    as (final & raw' & [E' R''] & V').
  exists mid,v,final. split; [exists raw; split; [exact E|now apply lift_result_correct]|].
  split; [|exact R'']. exists raw'. split; [exact E'|apply lift_result_correct].
  unfold v in V'. rewrite N.add_mod_idemp_l in V' by discriminate.
  replace (n+1+1) with (n+2) in V' by lia. exact V'.
Qed.
End Client.

(** Apply the import rule without opening the provider implementation. *)
From Stdlib Require Import List String NArith Uint63 ZArith.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Checks Require Import ContractLink.
From Componentize.Examples.minus Require Import MinusContract MinusProvider MinusBinary.
Require Import impl.
Import ListNotations.
Definition names := ["a"%string;"b"%string].
Definition answer m (a:args (minus_sig m)) : N.
Proof. destruct a as [x [y []]]. exact (Z.to_N (Uint63.to_Z (Impl.minus x y))). Defined.
Theorem linked_minus : exists s sm f, ready = Some (s,sm,f) /\
 forall dst dm dp, writable dst dm dp -> forall a b : Uint63.int,
 exists post final,
 linked_runs (u64_signature names) (u64_signature names) names (invokes s f) sm dst dm dp
   [VAL_num (VAL_int64 (iw a));VAL_num (VAL_int64 (iw b))] post final /\
 result_representation final dm BAnswer (retptr dp)
   (OkU64 (Z.to_N ((Uint63.to_Z a - Uint63.to_Z b) mod 2^63))).
Proof.
 destruct compiled_minus_contract as (s & sm & f & J & C). exists s,sm,f. split;[exact J|].
 intros dst dm dp W a b. set (args_ := existT _ a (existT _ b tt) : args (minus_sig sm)).
 assert (L : forall x:args (minus_sig sm), List.length (flat_arguments (minus_sig sm) x) = List.length names /\
   abi_words (flat_arguments (minus_sig sm) x)).
 { intros [x [y []]]. split;[reflexivity|]. repeat constructor; eexists; reflexivity. }
 assert (P : forall x st raw, ok_rep _ (projT2 (reification.result (minus_sig sm) x)) st raw (minus_model sm x) ->
   result_representation st sm BAnswer raw (OkU64 (answer sm x))).
 { intros [x [y []]];exact (fun _ _ H => H). }
 eapply (link_export_ok _ _ _ _ _ _ _ (answer sm) _ _ _ eq_refl eq_refl L P C W args_).
 intros final V. change (result_representation final dm BAnswer (retptr dp) (OkU64 (Z.to_N (Uint63.to_Z (Impl.minus a b))))) in V.
 unfold Impl.minus in V. now rewrite Uint63.sub_spec in V.
Qed.

(** The open client's only instruction at the component boundary is a forward
    with unchanged arguments. This proof quantifies over the implementation
    of the import; in particular it cannot inspect provider instructions. *)
Definition forward s dst dp (invoke:import_impl) argv final raw :=
 exists post, invoke s dst dp argv post final /\ raw = retptr dp.
Theorem linked_forward_contract : exists s sm f, ready = Some (s,sm,f) /\
 forall dst dm dp, writable dst dm dp -> export_contract (minus_sig dm) (minus_model dm)
  (forward s dst dp (connected (fun t => invokes t f) sm dm names (u64_signature names) (u64_signature names))).
Proof.
 destruct compiled_minus_contract as (s & sm & f & J & C). exists s,sm,f. split;[exact J|]. intros dst dm dp W.
 eapply (link_verified_caller (minus_sig sm) (minus_model sm) (fun t => invokes t f) sm dm names _ _
  (answer sm) (fun t => t=s) (fun _ _ => True) _ _ (forward s dst dp));try reflexivity.
 - intros [x [y []]]. split;[reflexivity|]. repeat constructor;eexists;reflexivity.
 - intros [x [y []]];exact (fun _ _ H => H).
 - intros t -> a. destruct (C a) as (st & raw & R & V). exists st,raw;auto.
 - intros invoke Import [x [y []]]. destruct (Import s dst dp (existT _ x (existT _ y tt)) eq_refl W)
     as (post & final & E & _ & V). exists final,(retptr dp). split;[exists post;split;[exact E|reflexivity]|exact V].
Qed.

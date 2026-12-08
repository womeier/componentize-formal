(** Client view of [plus1]. No fixture import: the same proof applies to
    any provider certified for this VeriFFI signature. *)
From Stdlib Require Import Uint63 NArith ZArith Lia List.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
Require Import impl.
Import ListNotations.

Definition component_word n := VAL_num (VAL_int64 (Wasm_int.Int64.repr (Z.of_N n))).
Definition unsigned63 x := Z.to_N (Uint63.to_Z x).
Definition plus1_rep mem : wasm_rep Uint63.int :=
  {| lower_argument := fun x => component_word (unsigned63 x);
     ok_rep := fun st raw x =>
       result_representation st mem BAnswer raw (OkU64 (unsigned63 x)) |}.
Definition plus1_sig mem :=
  @ARG wasm_rep Uint63.int (plus1_rep mem) (fun _ => @RES wasm_rep Uint63.int (plus1_rep mem)).
Definition plus1_model mem : reflect (plus1_sig mem).
Proof. intros [x []]. exact (Impl.plus1 x). Defined.

(** Use a provider's certificate. [runs] is its entry point's execution
    relation from the given initial state; [mem] is its result memory. *)
Theorem plus1_in_range_from_contract mem runs :
  export_contract (plus1_sig mem) (plus1_model mem) runs ->
  forall n, (n < 2^63)%N ->
    exists st raw, runs [component_word n] st raw /\
      result_representation st mem BAnswer raw (OkU64 ((n+1) mod 2^63)).
Proof.
  intros cert n Hn. set (x := Uint63.of_Z (Z.of_N n)).
  assert (X : Uint63.to_Z x = Z.of_N n).
  { unfold x. rewrite Uint63.of_Z_spec. apply Z.mod_small.
    change (0 <= Z.of_N n < 2^63)%Z. lia. }
  destruct (cert (existT _ x tt)) as (st & raw & call & ok).
  change (runs [component_word (unsigned63 x)] st raw) in call.
  change (result_representation st mem BAnswer raw (OkU64 (unsigned63 (Impl.plus1 x)))) in ok.
  exists st,raw. unfold unsigned63 in *. rewrite X,N2Z.id in call.
  split; [exact call|]. unfold Impl.plus1 in ok. rewrite Uint63.add_spec,X in ok.
  change (result_representation st mem BAnswer raw (OkU64 (Z.to_N ((Z.of_N n + 1) mod 2^63)))) in ok.
  rewrite <- (N2Z.id ((n+1) mod 2^63)), N2Z.inj_mod, N2Z.inj_add.
  exact ok.
Qed.

(** Transport a closure-level certificate through a separately verified
    adapter. [adapt] must work for any represented source result [y]; it
    neither assumes the increment equation nor inspects the source body. *)
Section Transport.
Context {ClosureArg Heap Raw : Type}.
Variable boxed : @representation ClosureArg Heap Raw Uint63.int.
Definition closure_sig :=
  @ARG _ Uint63.int boxed (fun _ => @RES _ Uint63.int boxed).
Definition closure_source : reflect closure_sig.
Proof. intros [x []]. exact (Impl.plus1 x). Defined.
Variable closure_runs : list ClosureArg -> Heap -> Raw -> Prop.
Variable mem : N.
Variable component_runs : list value -> store_record -> list value -> Prop.
Hypothesis adapt : forall x y h r,
  closure_runs [lower_argument _ boxed x] h r -> ok_rep _ boxed h r y ->
  exists st raw, component_runs [component_word (unsigned63 x)] st raw /\
    ok_rep _ (plus1_rep mem) st raw y.

Theorem lift_plus1_contract :
  export_contract closure_sig closure_source closure_runs ->
  export_contract (plus1_sig mem) (plus1_model mem) component_runs.
Proof.
  intros compiled [x []].
  destruct (compiled (existT _ x tt)) as (h & r & exec & post).
  exact (adapt x (Impl.plus1 x) h r exec post).
Qed.
End Transport.

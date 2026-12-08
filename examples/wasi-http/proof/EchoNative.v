(** The payload transfer in $box_string, using the *same* representation
    predicate as the pinned compiler's Rstring_v constructor. *)
From Stdlib Require Import List ZArith Uint63 Lia Relations.Relation_Operators.
From Wasm Require Import datatypes operations opsem host.
From CertiRocq.CodegenWasm Require Import LambdaANF_to_Wasm LambdaANF_to_Wasm_utils
  LambdaANF_to_Wasm_correct LambdaANF_to_Wasm_primops_correct
  LambdaANF_to_Wasm_primstrings_correct.
Import ListNotations.
Local Open Scope N_scope.

Theorem box_payload_correct `{host} hs sr fr m str src box frontier (count : nat) :
  let len := Z.to_N (Uint63.to_Z (PrimString.length str)) in
  N.of_nat count = len ->
  lookup_N (inst_mems (f_inst fr)) 0 = Some 0 ->
  smem sr (f_inst fr) = Some m ->
  src + len <= box ->
  box + 8 + len <= frontier -> frontier <= mem_length m ->
  (Z.of_N (mem_length m) < Wasm_int.Int32.modulus)%Z ->
  load_i32 m box = Some (VAL_int32 (N_to_i32 (box+8))) ->
  load_i32 m (box+4) = Some (VAL_int32 (N_to_i32 len)) ->
  (forall i, (Uint63.to_Z i < Z.of_N len)%Z ->
     mem_lookup (src + Z.to_N (Uint63.to_Z i)) (meminst_data m) =
     Some (char_byte (PrimString.get str i))) ->
  exists m',
    reduce_trans
      (hs,sr,fr,if Nat.eqb count 0 then [] else copy_code (box+8) src len)
      (hs,replace_memory sr m',fr,[]) /\
    string_in_memory str m' box frontier.
Proof.
  intros len E Hi Hm Hsep Hfront Hbound Hmax Hptr Hlen Hsrc.
  destruct count as [|n].
  - exists m. simpl in E. split.
    + assert (R : replace_memory sr m = sr).
      { unfold smem in Hm. rewrite Hi in Hm. destruct sr as [fs ts ms gs es ds].
        destruct ms; cbn in Hm; try discriminate. injection Hm as ->. reflexivity. }
      rewrite R. apply rt_refl.
    + split; [exact Hfront|]. split; [exact Hptr|]. split; [exact Hlen|].
      intros i Hb. fold len in Hb. pose proof (Uint63.to_Z_bounded i). lia.
  - destruct (memory_copy_fresh hs fr (S n) sr m (box+8) src Hi Hm
                ltac:(lia) ltac:(lia) Hmax)
      as (m' & R & Size & Ty & Payload & Frame).
    exists m'. split; [now rewrite <- E|].
    assert (F : forall a, a+4 <= box+8 -> load_i32 m' a = load_i32 m a).
    { intros a Ha. apply load_i32_bytes_frame; auto.
      intros q Q. apply Frame. left. lia. }
    split; [exact Hfront|]. rewrite !F by lia.
    split; [exact Hptr|]. split; [exact Hlen|].
    intros i Hb. apply payload_word_at; [rewrite Size; lia|exact Hb|].
    rewrite Payload; [now apply Hsrc|fold len in Hb; lia].
Qed.

From Stdlib Require Import List NArith ZArith Lia Uint63.
From compcert Require Import Memdata Coqlib Integers.
From Wasm Require Import interpreter_ctx.
From CertiRocq.CodegenWasm Require Import LambdaANF_to_Wasm_utils.
From wasmcomponents Require Import stateful_host stateful_execution.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Examples.plus1 Require Import Plus1 Plus1Range Plus1Contract.
From Componentize.Examples.plus2 Require Import Plus2Linked WordReplay.
From Componentize.Checks Require Export WordSummary.
Import ListNotations.
Open Scope list_scope.
Definition one := Wasm_int.Int64.repr 1.
Record lane := Lane { input:i64; sum:i64; output:i64; xb:eight; yb:eight }.
Definition stages (k:nat) l : list (nat*advice) := [(k,Guard);(52,WriteWord (octets (xb l)));(16,WriteWord (serialise_i64 one));
 (7,ReadWord (input l));(1,ReadWord one);(0,Bin (sum l));(0,Bin (output l));(0,WriteWord (octets (yb l)));
 (14,ReadWord (output l));(6,WriteWord (octets (yb l)))]%nat.
Definition evidence l := [CmpObs (input l) Wasm_int.Int64.zero; StoreObs (input l) (octets (xb l));
 StoreObs one (serialise_i64 one);LoadObs (octets (xb l)) (input l);LoadObs (serialise_i64 one) one;
 BinObs BOI_add (input l) one (sum l);BinObs BOI_and (sum l) mask (output l);
 StoreObs (output l) (octets (yb l));LoadObs (octets (yb l)) (output l);StoreObs (output l) (octets (yb l))].
Definition crossing l := [(25,ReadWord (output l));(2,WriteWord (octets (yb l)))]%nat.
Definition copied l := [LoadObs (octets (yb l)) (output l);StoreObs (output l) (octets (yb l))].
Definition twice l l' := (stages 27 l ++ crossing l ++ [(7%nat,ReadWord (output l))] ++
  [(25%nat,Guard);(47%nat,WriteWord (octets (xb l')))] ++ skipn 2 (stages 0 l') ++ crossing l')%list.
Definition journal l l' := evidence l ++ copied l ++ [LoadObs (octets (yb l)) (output l)] ++ evidence l' ++ copied l'.
(** Symbolic summary: only bytes and the decoded words are open terms. *)
Definition observed l l' := let? (s,m,f) := linked in report (twice l l') (start s f (input l),0%N) m.
Definition area l := repeat Byte.zero 8 ++ octets (yb l).
Lemma shape_success x y z u v bx byb bz :
 let l := Lane x u y bx byb in let l' := Lane y v z byb bz in
 observed l l' = Some (journal l l',area l').
Proof. destruct bx,byb,bz. vm_compute; reflexivity. Qed.

Definition inc (x:Uint63.int) := (x+1)%uint63.
Definition track x := Lane (iw x) (Wasm_int.Int64.iadd (iw x) one) (iw (inc x)) (enc (iw x)) (enc (iw (inc x))).
Lemma evidence_valid x : Forall valid (evidence (track x)).
Proof. unfold evidence,track;cbn [input output sum xb yb]. rewrite !enc_spec.
 repeat constructor; cbn [valid];try apply decode_word;try apply nonnegative.
 change (Some (VAL_int64 (Wasm_int.Int64.iand (Wasm_int.Int64.iadd (iw x) one) mask)) = Some (VAL_int64 (iw (inc x)))).
 now rewrite (uint63_add_i64_add x 1%uint63 : Wasm_int.Int64.iand (Wasm_int.Int64.iadd (iw x) one) mask = iw (inc x)). Qed.
Lemma copied_valid x : Forall valid (copied (track x)).
Proof. unfold copied,track;cbn [output yb];rewrite enc_spec;repeat constructor;apply decode_word. Qed.
Lemma journal_valid x : Forall valid (journal (track x) (track (inc x))).
Proof. unfold journal. repeat rewrite Forall_app. repeat split;try apply evidence_valid;try apply copied_valid.
 constructor;[apply (Forall_inv (copied_valid x))|constructor]. Qed.
Lemma inspect_area m ret x : inspect m ret = Some (area (track x)) ->
 let '(s,_,vs) := ret in result_representation s m BAnswer vs (OkU64 (unsigned63 (inc x))).
Proof.
 destruct ret as [[s fr] vs]. destruct vs as [|[v| |] [|w ws]];try discriminate; try solve [destruct v;discriminate].
 destruct v as [p| | |];try discriminate. cbn [inspect]. destruct (lookup_N _ _) eqn:M;[|discriminate].
 cbn [obind]. destruct (N.eqb _ _) eqn:A;[|discriminate]. intro R. constructor.
 exists m0,(area (track x)). split;[exact M|]. split;[now apply N.eqb_eq|]. split;[exact R|].
 replace (unsigned63 (inc x)) with (Z.to_N (Wasm_int.Int64.unsigned (iw (inc x)))).
 - apply area_ok; [reflexivity|]. change (wasm_deserialise (octets (enc (iw (inc x)))) T_i64 = VAL_int64 (iw (inc x))).
   rewrite enc_spec;apply decode_word.
 - unfold unsigned63,iw. rewrite uint63_unsigned_id; reflexivity || apply Uint63.to_Z_bounded.
Qed.
Lemma report_sound plan s f m i os x : report plan (start s f i,0%N) m = Some (os,area (track x)) ->
 Forall valid os -> exists st raw,
 (exists fr, reduce_trans (tt,s,empty_frame,instructions [word i] f) (tt,st,fr,v_to_e_list raw)) /\
 result_representation st m BAnswer raw (OkU64 (unsigned63 (inc x))).
Proof.
 unfold report. destruct (replay _ _) as [[obs [last d]]|] eqn:R;[|discriminate].
 cbn [obind]. destruct (checked_run 60 tt last d) as [[[st fr] vs]|] eqn:C;[|discriminate]. cbn [obind].
 destruct (inspect m (st,fr,vs)) eqn:I;[|discriminate]. intros E V. injection E as <- ->.
 apply replay_sound in R;[|exact V]. pose proof (advance_run _ 60 _ _ R) as K. cbn [fst snd] in K.
 exists st,vs. split;[exists fr|now apply (inspect_area m (st,fr,vs) x)].
 eapply checked_run_sound;[exact (proj1 (proj2_sig (interp_cfg_of_wasm _)))|]. rewrite C in K. exact K.
Qed.
Definition plus2_model m : reflect (plus1_sig m).
Proof. intros [x []]. exact (inc (inc x)). Defined.
Definition invokes s f args st raw := exists fr,
 reduce_trans (tt,s,empty_frame,instructions args f) (tt,st,fr,v_to_e_list raw).
Local Opaque linked report.
Theorem compiled_plus2_contract : exists s m f, linked = Some (s,m,f) /\
 export_contract (plus1_sig m) (plus2_model m) (invokes s f).
Proof.
 destruct linked as [[[s m] f]|] eqn:J.
 - exists s,m,f. split;[reflexivity|]. intros [x []].
   pose proof (shape_success (iw x) (iw (inc x)) (iw (inc (inc x)))
      (sum (track x)) (sum (track (inc x))) (enc (iw x)) (enc (iw (inc x))) (enc (iw (inc (inc x))))) as H.
   change (observed (track x) (track (inc x)) = Some (journal (track x) (track (inc x)),area (track (inc x)))) in H. unfold observed in H. rewrite J in H.
   pose proof (report_sound _ _ _ _ _ _ _ H (journal_valid x)) as K.
   change (exists st raw, invokes s f [component_word (unsigned63 x)] st raw /\
     result_representation st m BAnswer raw (OkU64 (unsigned63 (inc (inc x))))).
   unfold component_word,unsigned63 at 1. rewrite Z2N.id by apply Uint63.to_Z_bounded. exact K.
 - pose proof (shape_success one one one one one (enc one) (enc one) (enc one)) as H.
   unfold observed in H. rewrite J in H. discriminate.
Qed.

Theorem compiled_plus2_u64 n : (n < 2^64)%N -> exists s m f st raw,
 linked = Some (s,m,f) /\ invokes s f [component_word n] st raw /\
 result_representation st m BAnswer raw
   (if (n <? 2^63)%N then OkU64 ((n+2) mod 2^63) else OutOfRange).
Proof.
 intro B. destruct (n <? 2^63)%N eqn:E.
 - apply N.ltb_lt in E. set (x := Uint63.of_Z (Z.of_N n)).
   assert (X : Uint63.to_Z x = Z.of_N n) by (unfold x;rewrite Uint63.of_Z_spec;apply Z.mod_small;change (0 <= Z.of_N n < 2^63)%Z;lia).
   destruct compiled_plus2_contract as (s & m & f & J & C).
   destruct (C (existT _ x tt)) as (st & raw & R & V).
   change (invokes s f [component_word (unsigned63 x)] st raw) in R.
   unfold unsigned63 in R. rewrite X,N2Z.id in R. exists s,m,f,st,raw;split;[exact J|split;[exact R|]].
   change (result_representation st m BAnswer raw (OkU64 (unsigned63 (inc (inc x))))) in V.
   unfold unsigned63,inc in V. rewrite !Uint63.add_spec,X in V.
   change (result_representation st m BAnswer raw (OkU64 (Z.to_N (((Z.of_N n+1) mod 2^63+1) mod 2^63)))) in V.
   rewrite Z.add_mod_idemp_l in V by discriminate. rewrite <- Z.add_assoc in V.
   rewrite <- (N2Z.id ((n+2) mod 2^63)),N2Z.inj_mod,N2Z.inj_add. exact V.
 - apply N.ltb_ge in E. destruct (linked_case_sound _ _ (linked_out_of_range n ltac:(lia))) as (s & m & f & st & raw & fr & J & R & V).
   exists s,m,f,st,raw. split;[exact J|]. split;[exists fr;exact R|exact V].
Qed.

(** Replay cuts for both range checks, argument boxes, and the curried
    closure's subtract/mask. All operands and payload bytes are symbolic. *)
From Stdlib Require Import List NArith Uint63 ZArith.
From Wasm Require Import interpreter_ctx.
From CertiRocq.CodegenWasm Require Import LambdaANF_to_Wasm_utils.
From wasmcomponents Require Import stateful_host stateful_execution.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Checks Require Import WordSummary.
From Componentize.Examples.minus Require Import MinusBinary MinusContract.
Require Import impl.
Import ListNotations.
Definition plan x y u z bx by_ bz := [(24,Guard);(4,Guard);(52,WriteWord (octets bx));
 (64,WriteWord (octets by_));(21,ReadWord x);(1,ReadWord y);(0,Bin u);(0,Bin z);
 (0,WriteWord (octets bz));(14,ReadWord z);(6,WriteWord (octets bz))]%nat.
Definition evidence x y u z bx by_ bz :=
 [CmpObs x Wasm_int.Int64.zero;CmpObs y Wasm_int.Int64.zero;StoreObs x (octets bx);StoreObs y (octets by_);
 LoadObs (octets bx) x;LoadObs (octets by_) y;BinObs BOI_sub x y u;BinObs BOI_and u mask z;
 StoreObs z (octets bz);LoadObs (octets bz) z;StoreObs z (octets bz)].
Definition area bz := (repeat Integers.Byte.zero 8 ++ octets bz)%list.
Lemma binary_trace x y u z bx by_ bz :
 (let? (s,m,f) := ready in report (plan x y u z bx by_ bz) (entry s f x y,0%N) m) =
 Some (evidence x y u z bx by_ bz,area bz).
Proof. destruct bx,by_,bz;vm_compute;reflexivity. Qed.
Lemma valid_evidence a b : let x := MinusContract.iw a in let y := MinusContract.iw b in
 let z := MinusContract.iw (Impl.minus a b) in
 Forall valid (evidence x y (Wasm_int.Int64.isub x y) z (enc x) (enc y) (enc z)).
Proof. intros x y z. unfold evidence. rewrite !enc_spec. repeat constructor;cbn [valid];try apply nonnegative;try apply decode_word.
 change (Some (VAL_int64 (Wasm_int.Int64.iand (Wasm_int.Int64.isub x y) mask)) = Some (VAL_int64 z)).
 rewrite (uint63_sub_i64_sub a b : Wasm_int.Int64.iand (Wasm_int.Int64.isub x y) mask = z);reflexivity. Qed.
Definition invokes s f args st raw := exists fr,
 reduce_trans (tt,s,empty_frame,(v_to_e_list args ++ [AI_invoke f])%list) (tt,st,fr,v_to_e_list raw).
Lemma inspected m ret z : inspect m ret = Some (area (enc (MinusContract.iw z))) ->
 let '(s,_,vs) := ret in result_representation s m BAnswer vs (OkU64 (Z.to_N (Uint63.to_Z z))).
Proof.
 destruct ret as [[s fr] vs]. destruct vs as [|[v| |] [|w ws]];try discriminate; try solve [destruct v;discriminate].
 destruct v as [p| | |];try discriminate. cbn [inspect]. destruct (lookup_N _ _) eqn:M;[|discriminate].
 cbn [obind]. destruct (N.eqb _ _) eqn:A;[|discriminate]. intro R. constructor.
 exists m0,(area (enc (MinusContract.iw z))). split;[exact M|]. split;[now apply N.eqb_eq|]. split;[exact R|].
 replace (Z.to_N (Uint63.to_Z z)) with (Z.to_N (Wasm_int.Int64.unsigned (MinusContract.iw z))).
 - apply area_ok;[reflexivity|]. change (wasm_deserialise (octets (enc (MinusContract.iw z))) T_i64 = VAL_int64 (MinusContract.iw z)). now rewrite enc_spec,decode_word.
 - unfold MinusContract.iw;now rewrite uint63_unsigned_id.
Qed.
Local Opaque ready replay checked_run.
Theorem compiled_minus_contract : exists s m f, ready = Some (s,m,f) /\
 export_contract (minus_sig m) (minus_model m) (invokes s f).
Proof.
 destruct ready as [[[s m] f]|] eqn:J.
 2:{ pose proof (binary_trace (iw 0) (iw 0) (iw 0) (iw 0) (enc (iw 0)) (enc (iw 0)) (enc (iw 0))) as H. rewrite J in H;discriminate. }
 exists s,m,f. split;[reflexivity|]. intros [a [b []]]. set (x:=iw a). set (y:=iw b). set (z:=iw (Impl.minus a b)).
 set (u:=Wasm_int.Int64.isub x y). pose proof (binary_trace x y u z (enc x) (enc y) (enc z)) as H.
 rewrite J in H. cbn [obind] in H. unfold report in H.
 destruct (replay (plan x y u z (enc x) (enc y) (enc z)) (entry s f x y,0%N)) as [[os [last d]]|] eqn:R;[|discriminate]. cbn [obind] in H.
 destruct (checked_run 60 tt last d) as [[[st fr] vs]|] eqn:C;[|discriminate]. cbn [obind] in H.
 destruct (inspect m (st,fr,vs)) eqn:I;[|discriminate]. injection H as -> ->.
 apply replay_sound in R;[|exact (valid_evidence a b)]. pose proof (advance_run _ 60 _ _ R) as K. cbn [fst snd] in K. rewrite C in K.
 exists st,vs. split;[exists fr|exact (inspected m (st,fr,vs) _ I)].
 eapply checked_run_sound;[exact (proj1 (proj2_sig (interp_cfg_of_wasm _)))|exact K].
Qed.

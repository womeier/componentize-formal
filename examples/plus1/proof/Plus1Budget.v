(** Budget of two arbitrary (not necessarily consecutive) Uint63 inputs to
    the very same compiled provider. The first call's final store is reused. *)
From Stdlib Require Import List NArith Uint63 ZArith.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host stateful_execution.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Examples.plus1 Require Import Plus1Contract Plus1 Plus1Range.
From Componentize.Examples.plus2 Require Import Plus2Linked WordReplay Plus2Success Plus2Contract.
Import ListNotations.
Definition second l := ([(21,Guard);(47,WriteWord (octets (xb l)))]%nat ++ skipn 2 (stages 0 l))%list.
Definition audit s m f plan l :=
 let? (os,(last,d)) := replay plan (start s f (input l),0%N) in
 let? ret := checked_run 60 tt last d in let? bs := inspect m ret in
 let '(st,_,_) := ret in Some (os,st,bs).
Definition audits l1 l2 := let? (s,m,f) := Plus1.ready in
 let? (os,s1,bs) := audit s m f (stages 21 l1) l1 in
 let? (os',_,bs') := audit s1 m f (second l2) l2 in Some (os,bs,os',bs').
Lemma both l1 l2 : audits l1 l2 = Some (evidence l1,area l1,evidence l2,area l2).
Proof. destruct l1 as [? ? ? [] []], l2 as [? ? ? [] []]. vm_compute; reflexivity. Qed.
Lemma audit_sound s m f plan x t : audit s m f plan (track x) = Some (evidence (track x),t,area (track x)) ->
 exists vs, invokes s f [component_word (unsigned63 x)] t vs /\
 result_representation t m BAnswer vs (OkU64 (unsigned63 (inc x))).
Proof.
 unfold audit. destruct (replay _ _) as [[os [last d]]|] eqn:R; [|discriminate].
 cbn [obind]. destruct (checked_run 60 tt last d) as [[[st fr] vs]|] eqn:C;[|discriminate].
 cbn [obind]. destruct (inspect m (st,fr,vs)) eqn:I;[|discriminate]. intro E. injection E as -> -> ->.
 apply replay_sound in R;[|apply evidence_valid]. pose proof (advance_run _ 60 _ _ R) as K. cbn [fst snd] in K. rewrite C in K.
 exists vs. split;[exists fr|now apply (inspect_area m (t,fr,vs) x)].
 unfold component_word,unsigned63. rewrite Z2N.id by apply Uint63.to_Z_bounded.
 eapply checked_run_sound;[exact (proj1 (proj2_sig (interp_cfg_of_wasm _)))|exact K].
Qed.
Local Opaque Plus1.ready audit.
Lemma budget_pair s m f x y : Plus1.ready = Some (s,m,f) ->
 exists mid final,
 audit s m f (stages 21 (track x)) (track x) = Some (evidence (track x),mid,area (track x)) /\
 audit mid m f (second (track y)) (track y) = Some (evidence (track y),final,area (track y)).
Proof.
 intro J. pose proof (both (track x) (track y)) as B. unfold audits in B. rewrite J in B. cbn [obind] in B.
 destruct (audit s _ _ _ _) as [[[o mid] b]|] eqn:E; [|discriminate]. cbn [obind] in B.
 destruct (audit mid _ _ _ _) as [[[o' final] b']|] eqn:E'; [|discriminate].
 injection B as -> -> -> ->. exists mid,final. auto.
Qed.
Definition capacity s m f (k:nat) t := match k with
 | O => True | S O => exists x, audit s m f (stages 21 (track x)) (track x) = Some (evidence (track x),t,area (track x))
 | S (S O) => t = s | _ => False end.
Theorem compiled_provider_budget : exists s m f, Plus1.ready = Some (s,m,f) /\ capacity s m f 2 s /\
 forall k t, capacity s m f (S k) t -> export_contract (plus1_sig m) (plus1_model m)
  (fun args st raw => invokes t f args st raw /\ capacity s m f k st).
Proof.
 destruct Plus1.ready as [[[s m] f]|] eqn:J.
 2:{ pose proof (both (track 0%uint63) (track 0%uint63)) as B. unfold audits in B;rewrite J in B;discriminate. }
 exists s,m,f. split;[reflexivity|]. split;[reflexivity|]. intros [|[|k]] t H [x []];[| |contradiction].
 - destruct H as [prev P]. destruct (budget_pair _ _ _ prev x J) as (mid & final & E & E').
   rewrite P in E. injection E as <-. destruct (audit_sound _ _ _ _ _ _ E') as (vs & Run & Rep).
   exists final,vs. exact (conj (conj Run I) Rep).
 - change (t=s) in H;subst t. destruct (budget_pair _ _ _ x x J) as (mid & final & E & E').
   destruct (audit_sound _ _ _ _ _ _ E) as (vs & Run & Rep).
   exists mid,vs. exact (conj (conj Run (ex_intro _ x E)) Rep).
Qed.
Corollary deployed_two_call_trace : exists s m f, Plus1.ready = Some (s,m,f) /\
 forall n, (n < 2^63)%N -> exists mid v final,
 call m (fun st => invokes st f) s n mid (OkU64 v) /\
 call m (fun st => invokes st f) mid v final (OkU64 ((n+2) mod 2^63)).
Proof.
 destruct compiled_provider_budget as (s & m & f & J & R & P). exists s,m,f. split;[exact J|]. intros n H.
 destruct (plus2_from_contract m _ _ P s n R H) as (mid & v & final & A & B & _). eauto 8.
Qed.

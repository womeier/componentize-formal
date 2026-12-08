(** Transfer of a successful indirect result. WasmCert's [store] is used
    separately for the one-byte discriminant and the eight-byte payload. *)
From Stdlib Require Import List NArith ZArith Lia.
From compcert Require Import Memdata Integers.
From Wasm Require Import operations list_extra.
From wasmcomponents Require Import stateful_host.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From Componentize.Checks Require Import Boxing.
Import ListNotations.
Open Scope N_scope.

Lemma store_exact dst a off bs len : length bs = len ->
  a+off+N.of_nat len <= operations.mem_length dst ->
  exists dst', store dst a off bs len = Some dst' /\
    operations.mem_length dst' = operations.mem_length dst /\
    (forall q, q < a+off \/ a+off+N.of_nat len <= q ->
      mem_lookup q (meminst_data dst') = mem_lookup q (meminst_data dst)) /\
    (forall k b, nth_error bs k = Some b ->
      mem_lookup (a+off+N.of_nat k) (meminst_data dst') = Some b).
Proof.
 intros <- B. destruct (write_region bs (meminst_data dst) (a+off) B)
   as (md & W & L & F & R). exists (Build_meminst (meminst_type dst) md).
 split; [|exact (conj L (conj F R))]. unfold store,write_bytes_meminst.
 rewrite (proj2 (N.leb_le _ _) B). unfold bytes_takefill.
 rewrite Nat.ltb_irrefl,firstn_all,W. reflexivity.
Qed.

Lemma memory_slice m p len : p + N.of_nat len <= operations.mem_length m ->
  exists bs, length bs = len /\ forall k b, nth_error bs k = Some b ->
     mem_lookup (p+N.of_nat k) (meminst_data m) = Some b.
Proof.
 revert p. induction len as [|len IH]; intros p H.
 - exists []. split; [reflexivity|intros [] ?; discriminate].
 - destruct (mem_lookup p (meminst_data m)) as [b|] eqn:E.
   2:{ exfalso. apply (@mem_lookup_ib _ (meminst_data m) p); [change (p < operations.mem_length m);rewrite Nat2N.inj_succ in H;lia|exact E]. }
   destruct (IH (p+1) ltac:(rewrite Nat2N.inj_succ in H; lia)) as (bs & L & R).
   exists (b::bs). split; [cbn; congruence|]. intros [|k] b' K.
   + inversion K; subst. now rewrite N.add_0_r.
   + rewrite Nat2N.inj_succ. replace (p+N.succ (N.of_nat k)) with (p+1+N.of_nat k) by lia.
     exact (R _ _ K).
Qed.

Definition word_value (i : i64) := Z.to_N (Wasm_int.Int64.unsigned i).
Theorem lower_ok_to_caller dst a i : a+16 <= operations.mem_length dst ->
 exists tagmem final bytes,
  store dst a 0 [Byte.zero] 1 = Some tagmem /\
  store tagmem a 8 (serialise_i64 i) 8 = Some final /\
  read_bytes final a 16 = Some bytes /\ area_value bytes (OkU64 (word_value i)) /\
  load final a 8 8 = Some (serialise_i64 i) /\
  wasm_deserialise (serialise_i64 i) T_i64 = VAL_int64 i /\
  (forall q, q <> a -> (q < a+8 \/ a+16 <= q) ->
    mem_lookup q (meminst_data final) = mem_lookup q (meminst_data dst)).
Proof.
 intro B. pose proof (encode_int_length 8 (Wasm_int.Int64.unsigned i)) as L.
 change (length (serialise_i64 i) = 8%nat) in L.
 destruct (store_exact dst a 0 [Byte.zero] 1 eq_refl ltac:(change (a+0+1 <= operations.mem_length dst);lia))
   as (t & T & Lt & Ft & Rt).
 destruct (store_exact t a 8 (serialise_i64 i) 8 L ltac:(rewrite Lt;change (a+8+8 <= operations.mem_length dst);lia))
   as (f & F & Lf & Ff & Rf).
 destruct (memory_slice f (a+1) 7 ltac:(rewrite Lf,Lt; change (a+1+7 <= operations.mem_length dst);lia)) as (pad & P & Rp).
 set (all := Byte.zero :: pad ++ serialise_i64 i).
 assert (D : wasm_deserialise (serialise_i64 i) T_i64 = VAL_int64 i).
 { unfold serialise_i64,wasm_deserialise. rewrite decode_encode_int,Z.mod_small;
   [now rewrite Wasm_int.Int64.repr_unsigned|apply Wasm_int.Int64.unsigned_range]. }
 assert (Full : read_bytes f a 16 = Some all).
 { replace 16%nat with (length all) by (unfold all; cbn [length]; rewrite length_app,P,L; reflexivity).
   apply read_region. intros [|k] b K.
   - injection K as <-. rewrite N.add_0_r,Ff by lia.
     specialize (Rt 0%nat Byte.zero eq_refl). now rewrite !N.add_0_r in Rt.
   - change (nth_error (pad ++ serialise_i64 i) k = Some b) in K.
     destruct (Nat.lt_ge_cases k 7).
     + rewrite nth_error_app1 in K by lia. rewrite Nat2N.inj_succ.
       replace (a+N.succ (N.of_nat k)) with (a+1+N.of_nat k) by lia. now apply Rp.
     + rewrite nth_error_app2,P in K by lia. specialize (Rf _ _ K).
       replace (a+N.of_nat (S k)) with (a+8+N.of_nat (k-7)) by lia. exact Rf. }
 exists t,f,all. split; [exact T|]. split; [exact F|]. split; [exact Full|]. split.
 - unfold all. constructor; [reflexivity|]. change (wasm_deserialise (skipn 7 (pad ++ serialise_i64 i)) T_i64 = VAL_int64 i).
   rewrite skipn_app,P,Nat.sub_diag. rewrite skipn_all2 by lia. exact D.
 - split.
   + unfold load. rewrite Lf,Lt. change (8+8) with 16. rewrite (proj2 (N.leb_le _ _) B).
     change (read_bytes f (a+8) 8 = Some (serialise_i64 i)). rewrite <- L. now apply read_region.
   + split; [exact D|]. intros q Q Hq. rewrite Ff by (change (q < a+8 \/ a+8+8 <= q);lia).
     apply Ft. change (q < a+0 \/ a+0+1 <= q);lia.
Qed.

Lemma read_region_inv m p len bs : read_bytes m p len = Some bs ->
  length bs = len /\ forall k b, nth_error bs k = Some b ->
    mem_lookup (p+N.of_nat k) (meminst_data m) = Some b.
Proof.
 unfold read_bytes. rewrite <- those_those0.
 assert (G : forall n start xs,
   those0 (map (fun off => mem_lookup (p+N.of_nat off) (meminst_data m))
             (seq.iota start n)) = Some xs -> length xs = n /\
   forall k b, nth_error xs k = Some b ->
     mem_lookup (p+N.of_nat (start+k)) (meminst_data m) = Some b).
 { induction n; intros j xs H; cbn [seq.iota map those0] in H.
   - inversion H; subst. split; [reflexivity|intros [] ?;discriminate].
   - destruct (mem_lookup _ _) eqn:E; [|discriminate].
     destruct (those0 _) eqn:T; [|discriminate]. inversion H; subst.
     destruct (IHn _ _ T) as [L A]. split; [cbn;congruence|].
     intros [|k] b' K; [inversion K;subst;now rewrite Nat.add_0_r|].
     replace (j+S k)%nat with (S j+k)%nat by lia. now apply A. }
 apply (G len 0%nat bs).
Qed.

(** The value supplied by the provider contract is the one loaded by the
    caller after lowering; the two addresses need not be equal. *)
Theorem transfer_ok src p dst a n :
  (exists bytes, read_bytes src p 16 = Some bytes /\ area_value bytes (OkU64 n)) ->
  a+16 <= operations.mem_length dst ->
  exists i srcbytes t f bs,
    load src p 0 1 = Some [Byte.zero] /\ load src p 8 8 = Some srcbytes /\
    wasm_deserialise srcbytes T_i64 = VAL_int64 i /\ word_value i = n /\
    store dst a 0 [Byte.zero] 1 = Some t /\ store t a 8 (serialise_i64 i) 8 = Some f /\
    load f a 8 8 = Some (serialise_i64 i) /\ wasm_deserialise (serialise_i64 i) T_i64 = VAL_int64 i /\
    read_bytes f a 16 = Some bs /\ area_value bs (OkU64 n).
Proof.
 intros (bytes & R & V) B. destruct (read_region_inv _ _ _ _ R) as [L Point].
 inversion V as [tag rest i Tag D | ? ? ? ? ? ? Err]; subst.
 2:{ destruct Err as [[_ Bad]|[_ Bad]]; discriminate. }
 assert (T : tag = Byte.zero) by (rewrite <- (Byte.repr_unsigned tag),Tag;reflexivity).
 subst tag. assert (Src : p+16 <= operations.mem_length src).
 { destruct (nth_error (Byte.zero::rest) 15) as [b|] eqn:K.
   - specialize (Point _ _ K). change (mem_lookup (p+15) (meminst_data src) = Some b) in Point. destruct (N.lt_ge_cases (p+15) (operations.mem_length src)); [lia|].
     rewrite (@mem_lookup_oob _ (meminst_data src) (p+15) ltac:(change (p+15 >= operations.mem_length src);lia)) in Point;discriminate.
   - apply nth_error_None in K; pose proof (eq_ind _ (fun x => (x <= 15)%nat) K _ L) as Bad; exfalso; exact (Nat.nle_succ_diag_l 15 Bad). }
 set (pay := skipn 8 (Byte.zero::rest : list byte)).
 destruct (lower_ok_to_caller dst a i B) as (t & f & bs & W & W' & Read & Rep & Load & Des & Frame).
 exists i,pay,t,f,bs. split.
 - unfold load. change (N.add 0 1) with 1. assert (B1 : p+1 <= operations.mem_length src) by lia. rewrite (proj2 (N.leb_le _ _) B1),N.add_0_r.
   change (read_bytes src p (length [Byte.zero]) = Some [Byte.zero]). apply read_region.
   intros [|[|k]] b K; try discriminate. exact (Point 0%nat b K).
 - split.
   + unfold load. change (8+8) with 16. rewrite (proj2 (N.leb_le _ _) Src).
     assert (Lp : length pay = 8%nat) by (unfold pay;rewrite length_skipn;exact (f_equal (fun n => (n-8)%nat) L)).
     change (read_bytes src (p+8) 8 = Some pay). rewrite <- Lp. apply read_region.
     intros k b K. unfold pay in K. rewrite nth_error_skipn in K.
     replace (p+8+N.of_nat k) with (p+N.of_nat (8+k)) by lia. exact (Point _ _ K).
   + repeat split; assumption.
Qed.

Corollary transfer_contract_ok st srcmem raw n dst a :
  result_representation st srcmem BAnswer raw (OkU64 n) ->
  a+16 <= operations.mem_length dst ->
  exists ptr src i bytes t f out,
    raw = [VAL_num (VAL_int32 ptr)] /\ lookup_N (s_mems st) srcmem = Some src /\
    load src (Z.to_N (Wasm_int.Int32.unsigned ptr)) 8 8 = Some bytes /\
    wasm_deserialise bytes T_i64 = VAL_int64 i /\ word_value i = n /\
    store dst a 0 [Byte.zero] 1 = Some t /\ store t a 8 (serialise_i64 i) 8 = Some f /\
    load f a 8 8 = Some (serialise_i64 i) /\ wasm_deserialise (serialise_i64 i) T_i64 = VAL_int64 i /\
    read_bytes f a 16 = Some out /\ area_value out (OkU64 n).
Proof.
 intros H B. apply lift_result_correct in H. destruct raw as [|[v| |] [|w ws]];try discriminate.
 destruct v as [ptr| | |];try discriminate. apply read_answer_spec in H.
 destruct H as (src & orig & M & Align & R & V).
 destruct (transfer_ok _ _ _ _ _ (ex_intro _ orig (conj R V)) B)
   as (i & bytes & t & f & out & Tag & Read & D & W & T & F & Load & D' & Full & Rep).
 exists ptr,src,i,bytes,t,f,out. repeat split;assumption.
Qed.

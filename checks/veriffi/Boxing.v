(** CertiRocq primitive integer box: one untagged eight-byte i64 payload.
    Work over WasmCert's abstract memory laws, including unaligned accesses. *)
From Stdlib Require Import List NArith ZArith Uint63 Lia.
From compcert Require Import Memdata.
From Wasm Require Import operations list_extra.
Import ListNotations.
Open Scope N_scope.
Section Boxes.
Context `{M : Memory}.

Lemma write_region bs m p : p + N.of_nat (length bs) <= memory.mem_length m ->
  exists m', write_bytes m p bs = Some m' /\
    memory.mem_length m' = memory.mem_length m /\
    (forall q, q < p \/ p + N.of_nat (length bs) <= q ->
       mem_lookup q m' = mem_lookup q m) /\
    (forall k b, nth_error bs k = Some b ->
       mem_lookup (p + N.of_nat k) m' = Some b).
Proof.
  revert m p. induction bs as [|b bs IH]; intros m p B.
  - exists m. repeat split; auto. intros [] ? H; discriminate.
  - rewrite length_cons, Nat2N.inj_succ in B.
    destruct (mem_update p b m) as [mid|] eqn:U.
    2: { exfalso. apply (@mem_update_ib M m p b); [lia|exact U]. }
    pose proof (@mem_update_length M _ _ _ _ U) as L.
    destruct (IH mid (p+1) ltac:(lia)) as (m' & W & L' & F & R).
    exists m'. cbn [write_bytes]. rewrite U. split; [exact W|].
    split; [congruence|]. split.
    + intros q H. rewrite length_cons, Nat2N.inj_succ in H.
      rewrite F by lia. apply (@mem_update_lookup_ne M m mid q p b); [lia|exact U].
    + intros [|k] v E.
      * inversion E; subst. rewrite N.add_0_r,F by lia. eapply mem_update_lookup; eauto.
      * rewrite Nat2N.inj_succ. replace (p + N.succ (N.of_nat k)) with
          (p+1+N.of_nat k) by lia. now apply R.
Qed.

(** Reconstruct the contiguous WasmCert read from pointwise lookup facts. *)
Lemma read_region m bs p :
  (forall k b, nth_error bs k = Some b ->
     mem_lookup (p + N.of_nat k) (meminst_data m) = Some b) ->
  read_bytes m p (length bs) = Some bs.
Proof.
  intro H. unfold read_bytes. rewrite <- those_those0.
  assert (G : forall xs i,
    (forall k b, nth_error xs k = Some b ->
      mem_lookup (p + N.of_nat (i+k)) (meminst_data m) = Some b) ->
    those0 (map (fun off => mem_lookup (p + N.of_nat off) (meminst_data m))
                  (seq.iota i (length xs))) = Some xs).
  { induction xs as [|x xs IH]; intros i R; [reflexivity|].
    cbn [length seq.iota map]. specialize (R 0%nat x eq_refl) as E.
    rewrite Nat.add_0_r in E. rewrite E. cbn [those0].
    rewrite IH; [reflexivity|]. intros k b K.
    replace (S i + k)%nat with (i + S k)%nat by lia.
    exact (R (S k) b K). }
  now apply G.
Qed.

Theorem box_uint63 x (m : meminst) p :
  p + 8 <= operations.mem_length m ->
  let word := Wasm_int.Int64.repr (Uint63.to_Z x) in
  exists m' bs,
    store m p 0 (serialise_i64 word) 8 = Some m' /\
    load m' p 0 8 = Some bs /\
    wasm_deserialise bs T_i64 = VAL_int64 word /\
    Wasm_int.Int64.unsigned word = Uint63.to_Z x /\
    (forall q, q < p \/ p + 8 <= q ->
      mem_lookup q (meminst_data m') = mem_lookup q (meminst_data m)).
Proof.
  intros B word. set (bs := serialise_i64 word).
  assert (Len : length bs = 8%nat) by apply encode_int_length.
  destruct (write_region bs (meminst_data m) p ltac:(rewrite Len; exact B))
    as (md & W & L & F & R).
  exists (Build_meminst (meminst_type m) md),bs. split.
  - unfold store,write_bytes_meminst. rewrite N.add_0_r.
    change (N.of_nat 8) with 8. rewrite (proj2 (N.leb_le _ _) B). unfold bytes_takefill.
    rewrite Len. change (Nat.ltb 8 8) with false. cbn iota. replace (firstn 8 bs) with bs by
      (rewrite <- Len, firstn_all; reflexivity). now rewrite W.
  - split.
    + unfold load. change (operations.mem_length (Build_meminst (meminst_type m) md))
        with (memory.mem_length md). rewrite L.
      change (0 + 8) with 8. change (memory.mem_length (meminst_data m)) with (operations.mem_length m). rewrite (proj2 (N.leb_le _ _) B), N.add_0_r.
      change (read_bytes (Build_meminst (meminst_type m) md) p 8 = Some bs). rewrite <- Len. now apply read_region.
    + split.
      * unfold bs,serialise_i64,wasm_deserialise. rewrite decode_encode_int.
        rewrite Z.mod_small; [now rewrite Wasm_int.Int64.repr_unsigned|].
        apply Wasm_int.Int64.unsigned_range.
      * split.
        -- apply Wasm_int.Int64.unsigned_repr. pose proof (Uint63.to_Z_bounded x).
           change (0 <= Uint63.to_Z x < 2^63)%Z in H.
           change (0 <= Uint63.to_Z x <= 2^64-1)%Z. lia.
        -- now rewrite Len in F.
Qed.
End Boxes.

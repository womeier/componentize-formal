From Stdlib Require Import ZArith Lia.
Open Scope Z_scope.

(** Byte-address arithmetic of string_realloc.wat for a fresh instance.
    The lowering allocates [n] bytes starting at zero. The adapter then
    aligns the heap to 8 and reserves a 24-byte frame. *)
Definition align_up (k n : Z) := ((n + k - 1) / k) * k.
Definition heap_end n := align_up 4 n.
Definition frame_end n := align_up 8 (heap_end n) + 24.
Definition pages n := (heap_end n + 31) / 65536 + 1.

Lemma aligned_bounds k n : 0 < k -> n <= align_up k n <= n + k - 1.
Proof.
  intros H. unfold align_up.
  pose proof (Z.div_mod (n+k-1) k ltac:(lia)).
  pose proof (Z.mod_pos_bound (n+k-1) k H). nia.
Qed.

Theorem echo_frame_capacity n : 0 <= n <= 2^20 ->
  n <= align_up 8 (heap_end n) /\
  frame_end n <= pages n * 65536 /\
  1 <= pages n <= 17.
Proof.
  intros Hn.
  pose proof (aligned_bounds 4 n ltac:(lia)).
  fold (heap_end n) in *.
  pose proof (aligned_bounds 8 (heap_end n) ltac:(lia)).
  unfold frame_end, pages.
  pose proof (Z.div_mod (heap_end n+31) 65536 ltac:(lia)).
  pose proof (Z.mod_pos_bound (heap_end n+31) 65536 ltac:(lia)).
  change (2^20) with 1048576 in Hn. lia.
Qed.

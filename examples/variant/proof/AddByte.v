(** The source operation saturates at too_big instead of returning a wrapped
    count. Both payload-bearing constructors use the same boundary. *)
From Stdlib Require Import Uint63 ZArith Lia.
Require Import interface impl.

Lemma successor_wrap n :
  ((n + 1) =? 0)%uint63 = Z.eqb (Uint63.to_Z n) (2^63-1).
Proof.
  apply Bool.eq_true_iff_eq. rewrite Uint63.eqb_spec, Z.eqb_eq.
  pose proof (Uint63.to_Z_bounded n) as B.
  change (0 <= Uint63.to_Z n < 2^63)%Z in B.
  split.
  - intro E. apply (f_equal Uint63.to_Z) in E. rewrite Uint63.add_spec in E.
    change ((Uint63.to_Z n + 1) mod 2^63 = 0)%Z in E.
    destruct (Z_lt_ge_dec (Uint63.to_Z n + 1) (2^63)); [rewrite Z.mod_small in E by lia|]; lia.
  - intro E. apply Uint63.to_Z_inj. rewrite Uint63.add_spec,E. reflexivity.
Qed.

Theorem add_byte_cases c : Impl.add_byte c =
  match c with
  | unknown => at_least 1
  | exactly n => if Z.eqb (Uint63.to_Z n) (2^63-1) then too_big else exactly (n+1)
  | at_least n => if Z.eqb (Uint63.to_Z n) (2^63-1) then too_big else at_least (n+1)
  | too_big => too_big
  end.
Proof. destruct c; cbn [Impl.add_byte]; now try rewrite successor_wrap. Qed.

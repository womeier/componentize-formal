(** Source specification of the binary subtraction export. *)
From Stdlib Require Import Uint63 ZArith.
Require Import impl.

Theorem minus_modulo a b :
  Uint63.to_Z (Impl.minus a b) = ((Uint63.to_Z a - Uint63.to_Z b) mod 2^63)%Z.
Proof. apply Uint63.sub_spec. Qed.

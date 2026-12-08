Require Import interface.
Module Impl <: W.
  Definition echo (s : WitUtf8.t) := s.
End Impl.
Theorem echo_exact s : proj1_sig (Impl.echo s) = proj1_sig s.
Proof. reflexivity. Qed.

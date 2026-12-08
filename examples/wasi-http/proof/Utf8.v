From Stdlib Require Import PrimString Uint63.
Require Import interface impl.
Open Scope pstring_scope.
Open Scope uint63_scope.

Example valid_multibyte : WitUtf8.valid_utf8 "🌍".
Proof. vm_compute. reflexivity. Qed.
Example valid_nul : WitUtf8.valid_utf8 (PrimString.make 1 0).
Proof. vm_compute. reflexivity. Qed.
Example invalid_overlong : ~ WitUtf8.valid_utf8 (PrimString.cat (PrimString.make 1 192) (PrimString.make 1 128)).
Proof. vm_compute. discriminate. Qed.
Example invalid_surrogate : ~ WitUtf8.valid_utf8 (PrimString.cat (PrimString.make 1 237) (PrimString.cat (PrimString.make 1 160) (PrimString.make 1 128))).
Proof. vm_compute. discriminate. Qed.
Example invalid_truncated : ~ WitUtf8.valid_utf8 (PrimString.make 1 240).
Proof. vm_compute. discriminate. Qed.
Theorem echo_preserves_utf8 (s : WitUtf8.t) :
  proj1_sig (Impl.echo s) = proj1_sig s /\ WitUtf8.valid_utf8 (proj1_sig (Impl.echo s)).
Proof. split; [reflexivity | apply proj2_sig]. Qed.

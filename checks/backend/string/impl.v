From Stdlib Require Import PrimString PrimStringAxioms Uint63 List Lia.
Require Import interface.

Local Open Scope uint63_scope.

(* Removing an ASCII prefix preserves UTF-8. Using the input byte length as
   the bound asks sub for the entire suffix, including embedded zero bytes. *)
Lemma suffix_valid s :
  WitUtf8.valid_utf8 s -> PrimString.get s 0 = 33 ->
  WitUtf8.valid_utf8 (PrimString.sub s 1 (PrimString.length s)).
Proof.
  unfold WitUtf8.valid_utf8.
  rewrite PrimStringAxioms.sub_spec, PrimStringAxioms.length_spec, PrimStringAxioms.get_spec.
  destruct (to_list s) as [|c tl]; cbn [skipn nth]; intros H E.
  - reflexivity.
  - change (c = 33) in E. subst c.
    change (WitUtf8.valid_bytes (firstn (S (List.length tl)) tl) = true).
    rewrite firstn_all2 by lia. exact H.
Qed.

Module Impl <: WrapperWorld.
  Definition strip_bang (s : WitUtf8.t) : WitUtf8.t.
  Proof.
    destruct s as [s H].
    destruct (PrimString.get s 0 =? 33) eqn:E.
    - refine (exist _ (PrimString.sub s 1 (PrimString.length s)) _).
      apply suffix_valid; [exact H | now apply Uint63.eqb_spec].
    - exact (exist _ s H).
  Defined.
End Impl.

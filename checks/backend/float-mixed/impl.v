From Stdlib Require Import PrimFloat Uint63.
Require Import interface.

Module Impl <: WrapperWorld.
  Definition adjust (x : sum (option int) float) : sum (option int) float :=
    match x with
    | inl n => inl (option_map (fun v => (v + 1)%uint63) n)
    | inr f => inr (PrimFloat.opp f)
    end.
End Impl.

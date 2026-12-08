From Stdlib Require Import PrimFloat.
Require Import interface.

Module Impl <: WrapperWorld.
  Definition negate := PrimFloat.opp.
End Impl.

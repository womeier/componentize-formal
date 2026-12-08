(* componentize-formal generate wrote this from the world `w`.
 *
 * The world's signature as a Module Type, so `rocq c` checks your
 * implementation against it: a mismatch is a type error in your file
 * rather than a component that misbehaves at run time.
 *
 * Note what is absent. `echo` returns result<string, error> in the
 * world and `WitUtf8.t -> WitUtf8.t` here. The ways the call can fail --
 * out of memory -- all belong to the adapter, and
 * a Rocq function has no way to produce any of them. *)
From Stdlib Require Import PrimString PrimStringAxioms Uint63 List.

(** The UTF-8 byte ranges of RFC 3629. Special second-byte bounds rule out
    overlong encodings, surrogates, and code points above U+10FFFF. *)
Module WitUtf8.
  Local Open Scope uint63_scope.
  Definition between lo hi (c : int) := ((lo <=? c) && (c <=? hi))%bool.
  Fixpoint valid_bytes (bs : list int) : bool :=
    match bs with
    | nil => true
    | cons c tl =>
      if c <=? 127 then valid_bytes tl else
      match tl with
      | cons d tl2 =>
        if between 194 223 c then between 128 191 d && valid_bytes tl2 else
        match tl2 with
        | cons e tl3 =>
          if between 224 239 c then
            between (if c =? 224 then 160 else 128) (if c =? 237 then 159 else 191) d &&
            between 128 191 e && valid_bytes tl3
          else match tl3 with
               | cons f tl4 => between 240 244 c &&
                 between (if c =? 240 then 144 else 128) (if c =? 244 then 143 else 191) d &&
                 between 128 191 e && between 128 191 f && valid_bytes tl4
               | nil => false end
        | nil => false end
      | nil => false end
    end%bool.
  Definition valid_utf8 (s : PrimString.string) : Prop :=
    valid_bytes (PrimStringAxioms.to_list s) = true.
  Definition t := { s : PrimString.string | valid_utf8 s }.
End WitUtf8.


Module Type W.
  (* export echo: func(s: string) -> result<string, error> *)
  Parameter echo : WitUtf8.t -> WitUtf8.t.
End W.

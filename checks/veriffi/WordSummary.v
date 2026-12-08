From Stdlib Require Import List NArith ZArith Lia Uint63.
From compcert Require Import Memdata Coqlib Integers.
From Wasm Require Import interpreter_ctx.
From CertiRocq.CodegenWasm Require Import LambdaANF_to_Wasm_utils.
From wasmcomponents Require Import stateful_host stateful_execution.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Checks Require Export WordReplay.
Import ListNotations.
Open Scope list_scope.
Record eight := Eight {b0:byte;b1:byte;b2:byte;b3:byte;b4:byte;b5:byte;b6:byte;b7:byte}.
Definition octets b := [b0 b;b1 b;b2 b;b3 b;b4 b;b5 b;b6 b;b7 b].
Definition mask := Wasm_int.Int64.repr (2^63-1).
Definition inspect m (ret:store_record*frame*list value) :=
 let '(s,_,vs) := ret in match vs with [VAL_num (VAL_int32 p)] =>
 let ptr := Wasm_int.N_of_uint i32m p in
 let? dst := lookup_N (s_mems s) m in
 if N.eqb (ptr mod 8) 0 then read_bytes dst ptr 16 else None | _=>None end.
Definition report plan c m := let? (os,(last,d)) := replay plan c in
 let? ret := checked_run 60 tt last d in let? bs := inspect m ret in Some (os,bs).
Definition enc (i:i64) := let bs := serialise_i64 i in let at_ k := nth k bs Byte.zero in
 Eight (at_ 0%nat)(at_ 1%nat)(at_ 2%nat)(at_ 3%nat)(at_ 4%nat)(at_ 5%nat)(at_ 6%nat)(at_ 7%nat).
Lemma enc_spec i : octets (enc i) = serialise_i64 i.
Proof. unfold enc. pose proof (encode_int_length 8 (Wasm_int.Int64.unsigned i)) as L.
 change (length (serialise_i64 i) = 8%nat) in L. generalize dependent (serialise_i64 i).
 intros bs L. do 8 (destruct bs as [|? bs];[discriminate|]); destruct bs; [reflexivity|discriminate]. Qed.
Definition iw x := Wasm_int.Int64.repr (Uint63.to_Z x).
Lemma decode_word i : wasm_deserialise (serialise_i64 i) T_i64 = VAL_int64 i.
Proof. unfold serialise_i64,wasm_deserialise. rewrite decode_encode_int,Z.mod_small;
 [now rewrite Wasm_int.Int64.repr_unsigned|apply Wasm_int.Int64.unsigned_range]. Qed.
Lemma nonnegative x : Wasm_int.Int64.lt (iw x) Wasm_int.Int64.zero = false.
Proof. pose proof (Uint63.to_Z_bounded x) as B. change (0 <= Uint63.to_Z x < 2^63)%Z in B.
 change ((if zlt (Wasm_int.Int64.signed (iw x)) 0 then true else false) = false).
 unfold iw,Wasm_int.Int64.signed. rewrite Wasm_int.Int64.unsigned_repr by (change (0 <= Uint63.to_Z x <= 2^64-1)%Z;lia).
 change ((if zlt (if zlt (Uint63.to_Z x) (2^63) then Uint63.to_Z x else (Uint63.to_Z x-2^64)%Z) 0 then true else false) = false).
 repeat destruct zlt;try reflexivity;lia. Qed.

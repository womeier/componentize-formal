(** Certificate for a sequence of i64 instruction cuts separated by ordinary
    WasmCert interpreter steps. Each cut records the actual operands. *)
From Stdlib Require Import List NArith.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host stateful_execution return_step.
From Componentize.Checks Require Export ReplaySteps.
Import ListNotations.
Definition cd := (cfg_tuple_ctx*N)%type.
Inductive advice := Guard | Bin (r:i64) | ReadWord (r:i64) | WriteWord (bs:bytes).
Inductive observation :=
 | CmpObs (x y:i64) | BinObs (op:binop_i) (x y z:i64)
 | LoadObs (bs:bytes) (z:i64) | StoreObs (x:i64) (bs:bytes).
Definition valid o := match o with
 | CmpObs x y => Wasm_int.Int64.lt x y = false
 | BinObs op x y z => app_binop (Binop_i op) (VAL_int64 x) (VAL_int64 y) = Some (VAL_int64 z)
 | LoadObs bs z => wasm_deserialise bs T_i64 = VAL_int64 z
 | StoreObs x bs => bs = serialise_i64 x end.
Definition word x := VAL_num (VAL_int64 x).
Definition save_bytes (s:store_record) inst a off bs :=
 let? addr := lookup_N (inst_mems inst) 0 in let? m := lookup_N (s_mems s) addr in
 let? m' := store m a off bs 8 in Some (upd_s_mem s (seq.set_nth m' (s_mems s) (N.to_nat addr) m')).
Definition reform s stack vs es (d:N) : option cd :=
 let? c := run_step_cfg_ctx_reform (s,stack,(vs,es),None) in Some (c,d).
Definition cut (a:advice) (c:cd) : option (observation*cd) :=
 let '(s,stack,(vs,es),oe,d) := c in match stack with
 | ((fc,lc)::more) => let finish o s vs := let? c' := reform s stack vs es d in Some (o,c') in
 match a,oe,vs with
 | Guard,Some (AI_basic (BI_relop T_i64 (Relop_i (ROI_lt SX_S)))),VAL_num (VAL_int64 y)::VAL_num (VAL_int64 x)::rest =>
   finish (CmpObs x y) s (VAL_num (VAL_int32 (wasm_bool false))::rest)
 | Bin z,Some (AI_basic (BI_binop T_i64 (Binop_i op))),VAL_num (VAL_int64 y)::VAL_num (VAL_int64 x)::rest =>
   match op with BOI_add | BOI_sub | BOI_and => finish (BinObs op x y z) s (word z::rest) | _ => None end
 | ReadWord z,Some (AI_basic (BI_load T_i64 None marg)),VAL_num (VAL_int32 p)::rest =>
   let? m := smem s (f_inst (FC_frame fc)) in
   let? bs := load m (Wasm_int.N_of_uint i32m p) (memarg_offset marg) 8 in
   finish (LoadObs bs z) s (word z::rest)
 | WriteWord bs,Some (AI_basic (BI_store T_i64 None marg)),VAL_num (VAL_int64 x)::VAL_num (VAL_int32 p)::rest =>
   let? s' := save_bytes s (f_inst (FC_frame fc)) (Wasm_int.N_of_uint i32m p) (memarg_offset marg) bs in
   finish (StoreObs x bs) s' rest
 | _,_,_ => None end | _ => None end.
Lemma option_branch {A B} (v:option A) x (E:v = Some x)
 (yes:forall x, v=Some x -> B) (no:v=None -> B) :
 (match v as z return v=z -> B with Some y => yes y | None => no end eq_refl) = yes x E.
Proof. subst v; reflexivity. Qed.
Lemma cut_sound a c o c' : cut a c = Some (o,c') -> valid o -> tick c = Some c'.
Proof.
 destruct c as [[[[s stk] [vs es]] oe] d]. destruct stk as [|[[l ar fr post] labels] stack]; [discriminate|].
 destruct a; cbn [cut]; intro E;
 repeat match type of E with
 | (match ?x with _ => _ end) = _ => destruct x eqn:?; cbn [obind] in E; try discriminate
 end; inversion E; subst; clear E.
 all: repeat match goal with H : (let? _ := ?e in _) = _ |- _ => destruct e eqn:? in H; cbn [obind] in H; try discriminate end;
  match goal with H : Some _ = Some _ |- _ => injection H as <- <- end; intro V.
 - match goal with H : reform ?s ?stk ?vs ?es ?d = _ |- _ =>
   change (reform s stk (VAL_num (VAL_int32 (wasm_bool (Wasm_int.Int64.lt i0 i)))::l1) es d = Some c)
   end. unfold valid in V. now rewrite V.
 - cbn [valid app_binop app_binop_i option_map] in V. injection V as <-. exact Heqo0.
 - cbn [valid app_binop app_binop_i option_map] in V. injection V as <-. exact Heqo0.
 - cbn [valid app_binop app_binop_i option_map] in V. injection V as <-. exact Heqo0.
 - cbn [tick checked_core_step run_one_step_ctx FC_frame] ; erewrite (option_branch _ _ Heqo0).
   erewrite (option_branch _ _ Heqo1). cbn [valid] in V. now rewrite V.
 - cbn [valid] in V. subst bs. change (smem_store s (f_inst fr) (Wasm_int.N_of_uint i32m i0) (memarg_offset m) (VAL_int64 i) T_i64 = Some s0) in Heqo0.
   cbn [tick checked_core_step run_one_step_ctx FC_frame]. match goal with |- context [@eqtype.eq_op ?t ?x ?y] => change (@eqtype.eq_op t x y) with true end. cbv iota beta. erewrite (option_branch _ _ Heqo0). exact Heqo1.
Qed.
Fixpoint replay (plan:list (nat*advice)) c : option (list observation*cd) :=
 match plan with [] => Some ([],c) | (k,a)::tl =>
 let? mid := advance k c in let? (o,next) := cut a mid in
 let? (obs,last) := replay tl next in Some (o::obs,last) end.
Fixpoint cost (plan:list (nat*advice)) := match plan with []=>0%nat | (k,_)::tl=> (k+S(cost tl))%nat end.
Lemma advance_app k j c mid : advance k c = Some mid -> advance (k+j) c = advance j mid.
Proof. revert c; induction k; intros c H; cbn [advance Nat.add] in *.
 - now injection H as ->.
 - destruct (tick c); [now apply IHk|discriminate]. Qed.
Lemma replay_sound plan c obs last : replay plan c = Some (obs,last) ->
 Forall valid obs -> advance (cost plan) c = Some last.
Proof. revert c obs. induction plan as [|[k a] more IH]; intros c obs E V.
 - inversion E; reflexivity.
 - cbn [replay] in E. destruct (advance k c) as [mid|] eqn:M; [|discriminate]. cbn [obind] in E.
   destruct (cut a mid) as [[o next]|] eqn:C; [|discriminate]. cbn [obind] in E.
   destruct (replay more next) as [[os fin]|] eqn:T; [|discriminate].
   injection E as <- <-. inversion V;subst. cbn [cost]. rewrite (advance_app _ _ _ _ M).
   cbn [advance]. rewrite (cut_sound _ _ _ _ C ltac:(assumption)). now apply (IH _ _ T).
Qed.

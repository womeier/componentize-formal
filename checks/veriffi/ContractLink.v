(** Synchronous contract linking for ordered u64 parameters and an indirect
    result<u64,enum{out-of-memory,out-of-range}>. We use distinct provider
    and caller stores. The lower below implements the successful branch. *)
From Stdlib Require Import List String NArith ZArith.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import stateful_host component_ast.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Checks Require Import IndirectMemory.
Import ListNotations.
Open Scope N_scope.

Definition replace_memory s addr m :=
 upd_s_mem s (seq.set_nth m (s_mems s) (N.to_nat addr) m).
Lemma replaced s addr old m : lookup_N (s_mems s) addr = Some old ->
 lookup_N (s_mems (replace_memory s addr m)) addr = Some m.
Proof.
 change (nth_error (s_mems s) (N.to_nat addr) = Some old ->
 nth_error (seq.set_nth m (s_mems s) (N.to_nat addr) m) (N.to_nat addr) = Some m).
 generalize (N.to_nat addr) (s_mems s). induction n;intros [|x xs] H;try discriminate;[reflexivity|now apply IHn].
Qed.
Definition ptr_addr (p:i32) := Z.to_N (Wasm_int.Int32.unsigned p).
Definition retptr (p:i32) := [VAL_num (VAL_int32 p)].
Definition copy_ok src sm raw dst dm dp := match raw with
 | [VAL_num (VAL_int32 sp)] =>
   let? source := lookup_N (s_mems src) sm in let? dest := lookup_N (s_mems dst) dm in
   let? tag := load source (ptr_addr sp) 0 1 in
   match tag with [t] => if Z.eqb (Integers.Byte.unsigned t) 0 then
     let? bytes := load source (ptr_addr sp) 8 8 in
     match wasm_deserialise bytes T_i64 with VAL_int64 i =>
       let? tagged := store dest (ptr_addr dp) 0 [t] 1 in
       let? final := store tagged (ptr_addr dp) 8 (serialise_i64 i) 8 in
       Some (replace_memory dst dm final)
     | _ => None end else None | _ => None end
 | _ => None end.
Definition writable dst dm dp := exists m, lookup_N (s_mems dst) dm = Some m /\
 ptr_addr dp mod 8 = 0 /\ ptr_addr dp + 16 <= operations.mem_length m.
Lemma copy_ok_sound src sm raw n dst dm dp :
 result_representation src sm BAnswer raw (OkU64 n) -> writable dst dm dp ->
 exists final, copy_ok src sm raw dst dm dp = Some final /\
 result_representation final dm BAnswer (retptr dp) (OkU64 n).
Proof.
 intros H (dest & M & A & B). apply lift_result_correct in H.
 destruct raw as [|[v| |] [|w ws]];try discriminate. destruct v as [sp| | |];try discriminate.
 apply read_answer_spec in H. destruct H as (source & orig & S & _ & R & V).
 destruct (transfer_ok _ _ _ _ _ (ex_intro _ orig (conj R V)) B)
 as (i & bs & t & f & out & Tag & Read & D & _ & T & F & _ & _ & Full & Rep).
 exists (replace_memory dst dm f). split.
 - cbn [copy_ok]. rewrite S,M. cbn [obind]. unfold ptr_addr at 1 2. rewrite Tag. cbn [obind].
   change (Z.eqb (Integers.Byte.unsigned Integers.Byte.zero) 0) with true.
   rewrite Read. cbn [obind]. rewrite D. change ((let? tagged := store dest (ptr_addr dp) 0 [Integers.Byte.zero] 1 in let? final := store tagged (ptr_addr dp) 8 (serialise_i64 i) 8 in Some (replace_memory dst dm final)) = Some (replace_memory dst dm f)). rewrite T. cbn [obind]. now rewrite F.
 - constructor. exists f,out. split;[now apply (replaced _ _ _ _ M)|]. auto.
Qed.

(** The imported and exported signatures here are resolved, before ABI
    flattening. [names] varies; the value types and error identity are fixed
    by this fragment. The guest call receives the original argument list. *)
Definition u64_signature names := Build_component_functype
 (map (fun n => (n,CVU64)) names) [(EmptyString,CVResult (Some CVU64) (Some (CVEnum ["out-of-memory"%string;"out-of-range"%string])))].
Definition abi_words (vs:list value) := Forall (fun v => exists i, v = VAL_num (VAL_int64 i)) vs.
Definition linked_runs imported exported names (runs:list value -> store_record -> list value -> Prop) sm dst dm dp argv post final :=
 imported = u64_signature names /\ exported = imported /\ List.length argv = List.length names /\ abi_words argv /\
 exists raw, runs argv post raw /\ copy_ok post sm raw dst dm dp = Some final.

(** Import rule for a separately proved caller. [K] may describe a later
    caller computation; it sees only the represented answer in caller memory. *)
Theorem link_export_ok (sig : reified wasm_rep) (model : reflect sig) runs sm names imported exported
 (answer : forall a : args sig, N) dst dm dp :
 imported = u64_signature names -> exported = imported ->
 (forall a, List.length (flat_arguments sig a) = List.length names /\ abi_words (flat_arguments sig a)) ->
 (forall a st raw, ok_rep _ (projT2 (reification.result sig a)) st raw (model a) ->
                  result_representation st sm BAnswer raw (OkU64 (answer a))) ->
 export_contract sig model runs -> writable dst dm dp ->
 forall a (K:store_record -> Prop),
 (forall final, result_representation final dm BAnswer (retptr dp) (OkU64 (answer a)) -> K final) ->
 exists post final, linked_runs imported exported names runs sm dst dm dp (flat_arguments sig a) post final /\ K final.
Proof.
 intros I E Args Post C W a K Cont. destruct (C a) as (st & raw & Call & Rep).
 destruct (copy_ok_sound _ _ _ _ _ _ _ (Post _ _ _ Rep) W) as (final & Copy & OK).
 exists st,final. split;[|now apply Cont]. unfold linked_runs. destruct (Args a) as [L A]. repeat split;auto. eauto.
Qed.

(** Client substitution. An open caller is verified once against an import
    specification, quantifying over its implementation. Instantiating that
    proof with the concrete cross-memory call preserves the caller's own
    VeriFFI export contract. The provider post-store is exposed for subsequent
    calls; [enabled] may express a provider-specific capacity invariant. *)
Section ClientLink.
Variable sig : reified wasm_rep.
Variable model : reflect sig.
Variable provider : store_record -> list value -> store_record -> list value -> Prop.
Variable sm dm : N.
Variable names : list string.
Variable imported exported : component_functype.
Variable answer : args sig -> N.
Variable enabled : store_record -> Prop.
Variable preserves : store_record -> store_record -> Prop.
Definition import_impl := store_record -> store_record -> i32 -> list value -> store_record -> store_record -> Prop.
Definition import_spec (invoke:import_impl) := forall s dst dp a,
 enabled s -> writable dst dm dp -> exists post final,
 invoke s dst dp (flat_arguments sig a) post final /\ preserves s post /\
 result_representation final dm BAnswer (retptr dp) (OkU64 (answer a)).
Definition connected : import_impl := fun s dst dp =>
 linked_runs imported exported names (provider s) sm dst dm dp.
Theorem link_verified_caller (client_sig:reified wasm_rep) (client_model:reflect client_sig)
 (client:import_impl -> list value -> store_record -> list value -> Prop) :
 imported = u64_signature names -> exported = imported ->
 (forall a, List.length (flat_arguments sig a) = List.length names /\ abi_words (flat_arguments sig a)) ->
 (forall a st raw, ok_rep _ (projT2 (reification.result sig a)) st raw (model a) ->
                  result_representation st sm BAnswer raw (OkU64 (answer a))) ->
 (forall s, enabled s -> export_contract sig model (fun argv post raw => provider s argv post raw /\ preserves s post)) ->
 (forall invoke, import_spec invoke -> export_contract client_sig client_model (client invoke)) ->
 export_contract client_sig client_model (client connected).
Proof.
 intros I E Args Post Cert Caller. apply Caller. intros s dst dp a En W.
 destruct (link_export_ok _ _ _ _ _ _ _ _ _ _ _ I E Args Post (Cert s En) W a _ (fun final H => H))
  as (post & final & [Hi [He [Len [Words [raw [[Run Inv] Copy]]]]]] & OK).
 exists post,final. split;[|auto]. unfold connected,linked_runs. repeat split;auto. eauto.
Qed.
End ClientLink.

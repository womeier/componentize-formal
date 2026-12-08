(** Translation validation for the two-field record fixture. *)
From Stdlib Require Import List String NArith ZArith Uint63.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import component_binary_parser component_ast
  stateful_host stateful_execution.
From wasmcomponents.examples Require Import indirect_abi_semantics.
From VeriFFI.wasm Require Import Contracts.
From Componentize.Checks Require Import UnaryShell.
From Componentize.Examples.record Require Import GrowBinary.
Require Import interface impl.
From compcert Require Import Integers.
Import ListNotations.
Open Scope string_scope.
Open Scope N_scope.

Definition unsigned (x : Uint63.int) := Z.to_N (Uint63.to_Z x).
Definition arg n := VAL_num (VAL_int64 (Wasm_int.Int64.repr (Z.of_N n))).
Definition grow_shell backend adapter := [
  DeclCoreModule backend;
  DeclType (CTInstance [CTDDefine (CTDefined (CVEnum ["out-of-memory";"out-of-range"]));
                        CTDExport "error" (CTR SortType 0)]);
  DeclImport ("certirocq:abi/errors@0.1.0",CTR SortInstance 0);
  DeclAlias (AliasExport SortType 0 "error");
  DeclImport ("error",CTR SortType 1);
  DeclType (CTDefined (CVRecord [("start",CVU64);("byte-length",CVU64)]));
  DeclImport ("span",CTR SortType 3);
  DeclCoreModule adapter;
  DeclCoreInstance (CoreInstantiate 0 []);
  DeclCoreInstance (CoreInstantiate 1 [("rocq",0)]);
  DeclAlias (AliasCoreExport SortCoreMemory 0 "memory");
  DeclType (CTDefined (CVResult (Some (CVIndex 4)) (Some (CVIndex 2))));
  DeclType (CTFunc (Build_component_functype [("s",CVIndex 4)] [("",CVIndex 5)]));
  DeclAlias (AliasCoreExport SortCoreFunc 1 "grow");
  DeclCanon (CanonLift 0 [CanonOptMemory 0] 6);
  DeclExport ("grow",SortFunc,0,None)].
Inductive answer := OkSpan (first len : N) | RangeError | MemoryError.
Definition ok_span s := OkSpan (unsigned (start s)) (unsigned (byte_length s)).
Definition load64 bs off := lift_u64 (VAL_num (wasm_deserialise (firstn 8 (skipn off bs)) T_i64)).
Definition decode st m vs :=
  match vs with [v] => let? ptr := lift_u32 v in
    let? mem := lookup_N (s_mems st) m in
    if N.eqb (ptr mod 8) 0 then let? bs := read_bytes mem ptr 24 in
    match bs with t::_ => match Byte.unsigned t with
      | 0%Z => let? x := load64 bs 8 in let? y := load64 bs 16 in Some (OkSpan x y)
      | 1%Z => let? e := nth_error bs 8 in match Byte.unsigned e with
          | 0%Z => Some MemoryError | 1%Z => Some RangeError | _ => None end
      | _ => None end | _ => None end else None
  | _ => None end.
(** One component argument expands to two ordered core operands. *)
Definition span_rep m : @representation (list value) store_record (list value) span :=
  {| lower_argument := fun s => [arg (unsigned (start s)); arg (unsigned (byte_length s))];
     ok_rep := fun st vs s => decode st m vs = Some (ok_span s) |}.
Definition descr m := @ARG _ span (span_rep m) (fun _ => @RES _ span (span_rep m)).
Definition source m : reflect (descr m).
Proof. intros [s []]. exact (Impl.grow s). Defined.
Definition ready :=
  match run_parse_component certirocq_bytes with inl (Build_component ds) =>
    match modules ds with [backend;adapter] => link "grow" backend adapter | _ => None end
  | _ => None end.
Definition instructions argv f := (v_to_e_list argv ++ [AI_invoke f])%list.
Definition run_at fuel m cfg :=
  let? (st,_,vs) := checked_run fuel tt cfg 0 in decode st m vs.
Definition check a b :=
  let? (s,m,f) := ready in run_at 500 m
    (proj1_sig (interp_cfg_of_wasm (s,(empty_frame,instructions [arg a;arg b] f)))).

Lemma run_at_sound fuel m cfg s es answer :
  ctx_to_cfg cfg = Some (s,(empty_frame,es)) -> run_at fuel m cfg = Some answer ->
  exists st vs fr, reduce_trans (tt,s,empty_frame,es) (tt,st,fr,v_to_e_list vs) /\
    decode st m vs = Some answer.
Proof.
  intros K. unfold run_at. destruct (checked_run fuel tt cfg 0) as [[[st fr] vs]|] eqn:C;
    cbn [obind]; try discriminate. intro H. exists st,vs,fr.
  split; [eapply checked_run_sound; eassumption|exact H].
Qed.

Definition verified_call argv answer :=
  exists ds backend adapter s m f st vs fr,
    run_parse_component certirocq_bytes = inl (Build_component ds) /\
    ordered ds = grow_shell backend adapter /\
    link "grow" backend adapter = Some (s,m,f) /\
    reduce_trans (tt,s,empty_frame,instructions argv f) (tt,st,fr,v_to_e_list vs) /\
    decode st m vs = Some answer.

Local Opaque checked_run run_parse_component instantiate_stateful link run_at.
Lemma transfer a b answer : check a b = Some answer -> verified_call [arg a;arg b] answer.
Proof.
  assert (Shape : match run_parse_component certirocq_bytes with
    | inl (Build_component ds) => match modules ds with
      | [b;a] => ordered ds = grow_shell b a | _ => False end
    | _ => False end) by (vm_compute; reflexivity).
  unfold check,ready. destruct (run_parse_component _) as [[ds]|msg] eqn:P; try contradiction.
  destruct (modules ds) as [|backend [|adapter [|rest more]]] eqn:M; try contradiction.
  destruct (link "grow" backend adapter) as [[[s m] f]|] eqn:L; cbn [obind]; [|discriminate].
  intro H. apply (run_at_sound _ _ _ _ _ _ (proj1 (proj2_sig (interp_cfg_of_wasm _)))) in H.
  destruct H as (st & vs & fr & S & R).
  exists ds,backend,adapter,s,m,f,st,vs,fr. repeat split; assumption.
Qed.

Theorem source_grow s : start (Impl.grow s) = start s /\
  Uint63.to_Z (byte_length (Impl.grow s)) = ((Uint63.to_Z (byte_length s) + 1) mod 2^63)%Z.
Proof. split; [reflexivity|apply Uint63.add_spec]. Qed.

Theorem compiled_grow s :
  In s [mk_span 0 42; mk_span 42 0; mk_span (Uint63.of_Z (2^32+1)) Uint63.max_int;
        mk_span Uint63.max_int (Uint63.of_Z (2^32+1))]%uint63 ->
  verified_call (List.concat (flat_arguments (descr 0) (existT _ s tt)))
                (ok_span (source 0 (existT _ s tt))).
Proof. intros [<-|[<-|[<-|[<-|[]]]]]; apply transfer; vm_compute; reflexivity. Qed.

Theorem grow_field_errors a b :
  In (a,b) [(2^63,0);(0,2^63)] ->
  verified_call [arg a;arg b] RangeError.
Proof. intros [H|[H|[]]]; inversion H; subst; apply transfer; vm_compute; reflexivity. Qed.

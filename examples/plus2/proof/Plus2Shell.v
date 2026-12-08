(** Tie fixture-specific linking to the ordered component declarations.
    Type-only host imports are satisfied by the declared error enum. *)
From Stdlib Require Import List String NArith.
From wasmcomponents Require Import component_binary_parser component_ast.
From wasmcomponents.examples Require Import certirocq_caller.
From Componentize.Examples.plus2 Require Import Plus2Linked.
From Componentize.Examples.plus1 Require Import Plus1Binary.
From Componentize.Checks Require Import UnaryShell ArtifactBytes.
Import ListNotations.
Open Scope N_scope. Open Scope string_scope. Open Scope list_scope.
Definition types := [DeclType (CTInstance [CTDDefine (CTDefined (CVEnum ["out-of-memory";"out-of-range"])); CTDExport "error" (CTR SortType 0)]);
 DeclImport ("certirocq:abi/errors@0.1.0", CTR SortInstance 0); DeclAlias (AliasExport SortType 0 "error"); DeclImport ("error",CTR SortType 1)].
Definition type_args := [("certirocq:abi/errors@0.1.0",SortInstance,0);("error",SortType,2)].
Definition outer_shell p c := types ++ [DeclComponent (Build_component p);DeclComponent (Build_component c);
 DeclInstance (ComponentInstantiate 0 type_args);DeclAlias (AliasExport SortFunc 1 "plus1");
 DeclInstance (ComponentInstantiate 1 (type_args++[("plus1",SortFunc,0)]));DeclAlias (AliasExport SortFunc 2 "plus2");DeclExport ("plus2",SortFunc,1,None)].
Definition caller_shell storage client := types ++ [DeclType (CTDefined (CVResult (Some CVU64) (Some (CVIndex 2))));
 DeclType (CTFunc (Build_component_functype [("val",CVU64)] [("",CVIndex 3)]));DeclImport ("plus1",CTR SortFunc 4);
 DeclCoreModule storage;DeclCoreInstance (CoreInstantiate 0 []);DeclAlias (AliasCoreExport SortCoreMemory 0 "memory");
 DeclCanon (CanonLower 0 [CanonOptMemory 0]);DeclCoreModule client;DeclCoreInstance (CoreFromExports [("inc",SortCoreFunc,0)]);
 DeclCoreInstance (CoreInstantiate 1 [("s",0);("p",1)]);DeclAlias (AliasCoreExport SortCoreFunc 2 "run");
 DeclCanon (CanonLift 1 [CanonOptMemory 0] 4);DeclExport ("plus2",SortFunc,1,None)].
Theorem checked_shells : match run_parse_component (wasm_bytes Plus2Linked.raw) with
 | inl (Build_component ds) => match nested_components ds with [p;c] => match modules p,modules c with
 | [b;a],[s;f] => ordered ds = outer_shell p c /\ ordered c = caller_shell s f /\
 ordered p = unary_shell "plus1" "val" CVU64 b a /\ run_parse_component Plus1Binary.certirocq_bytes = inl (Build_component p)
 | _,_ => False end | _ => False end | _ => False end.
Proof. vm_compute;repeat split;reflexivity. Qed.

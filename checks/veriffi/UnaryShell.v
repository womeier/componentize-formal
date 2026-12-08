(** Fresh invocation of the generated component, with its WIT error type
    imports satisfied by the declared enum. Custom sections have no effect. *)
From Stdlib Require Import List String NArith ZArith.
From compcert Require Import Integers.
From Wasm Require Import interpreter_ctx.
From wasmcomponents Require Import component_binary_parser component_ast
  stateful_host stateful_execution.
Import ListNotations.
Open Scope string_scope.
Open Scope N_scope.
(** Recognize precisely the supported linked shell. Indices below are in
    the separate module/instance/function/memory/type spaces, not byte offsets. *)
Definition scalar_shell (name : string) params (ty : component_valtype) backend adapter := [
  DeclCoreModule backend;
  DeclType (CTInstance [CTDDefine (CTDefined (CVEnum ["out-of-memory";"out-of-range"]));
                        CTDExport "error" (CTR SortType 0)]);
  DeclImport ("certirocq:abi/errors@0.1.0",CTR SortInstance 0);
  DeclAlias (AliasExport SortType 0 "error");
  DeclImport ("error",CTR SortType 1);
  DeclCoreModule adapter;
  DeclCoreInstance (CoreInstantiate 0 []);
  DeclCoreInstance (CoreInstantiate 1 [("rocq",0)]);
  DeclAlias (AliasCoreExport SortCoreMemory 0 "memory");
  DeclType (CTDefined (CVResult (Some ty) (Some (CVIndex 2))));
  DeclType (CTFunc (Build_component_functype params [("",CVIndex 3)]));
  DeclAlias (AliasCoreExport SortCoreFunc 1 name);
  DeclCanon (CanonLift 0 [CanonOptMemory 0] 4);
  DeclExport (name,SortFunc,0,None)].
Definition unary_shell name param ty := scalar_shell name [(param,ty)] ty.
Definition ordered := filter (fun d => match d with DeclCustom _ _ => false | _ => true end).
Definition frame_name f name :=
  named name (map (fun e => (String.string_of_list_byte (exportinst_name e),
                              exportinst_val e)) (inst_exports (f_inst f))).
Definition link (name : string) backend adapter :=
  let? (s,r) := instantiate_stateful 100 empty_stateful_store backend [] in
  let? externs := traverse (fun i =>
    if String.eqb (String.string_of_list_byte (imp_module i)) "rocq"
    then frame_name r (String.string_of_list_byte (imp_name i)) else None)
    (mod_imports adapter) in
  let? (s',a) := instantiate_stateful 100 s adapter externs in
  match frame_name r "memory", frame_name a name with
  | Some (EV_mem m), Some (EV_func f) => Some (s',m,f) | _,_ => None end.

Definition modules ds := flat_map (fun d => match d with
  | DeclCoreModule m => [m] | _ => [] end) ds.

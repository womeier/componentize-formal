(** The native closure in the bytes served by the echo example. Offsets below
    identify the embedded core module in this artifact, not a component parser. *)
From Stdlib Require Import List PArray Uint63 ZArith Relations.Relation_Operators.
From ReadFile Require Import ReadFile.
From Wasm Require Import datatypes operations host opsem binary_format_parser.
Import ListNotations.
From EchoArtifact Extra Dependency "json-echo.component.wasm" as artifact.
ReadFileBytes artifact As raw.

Definition embedded_core :=
  map (fun i => PArray.get raw (Uint63.of_Z (Z.of_nat i))) (seq 2667 5747).
Definition deployed_body :=
  match run_parse_module embedded_core with
  | Some m => option_map modfunc_body (nth_error (mod_funcs m) 2)
  | None => None
  end.

Lemma closure_code : deployed_body =
  Some [BI_local_get 1%N; BI_global_set 2%N; BI_return].
Proof. vm_compute. reflexivity. Qed.

(** Given the call frame and the writable result global, executing the
    compiled body returns precisely the input descriptor pointer in global 2.
    No host call or linear-memory operation occurs. *)
Theorem deployed_closure_steps `{host} hs s s' outer inner p body :
  deployed_body = Some body ->
  lookup_N (f_locs inner) 1%N = Some p ->
  supdate_glob s (f_inst inner) 2%N p = Some s' ->
  reduce_trans (hs,s,outer,[AI_frame 0 inner (map AI_basic body)])
               (hs,s',outer,[]).
Proof.
  rewrite closure_code. intros [= <-] Hget Hset.
  apply rt_trans with (y := (hs,s,outer,[AI_frame 0 inner
    [v_to_e p; AI_basic (BI_global_set 2%N); AI_basic BI_return]])).
  - apply rt_step. cbn. apply r_frame.
    eapply r_label with (lh := LH_base [] [AI_basic (BI_global_set 2%N); AI_basic BI_return]).
    + eapply r_local_get; exact Hget.
    + reflexivity.
    + reflexivity.
  - apply rt_trans with (y := (hs,s',outer,[AI_frame 0 inner [AI_basic BI_return]])).
    + apply rt_step. cbn. apply r_frame.
      eapply r_label with (lh := LH_base [] [AI_basic BI_return]).
      * eapply r_global_set; exact Hset.
      * reflexivity.
      * reflexivity.
    + apply rt_step. cbn. apply r_simple.
      eapply rs_return with (lh := LH_base [] []); reflexivity.
Qed.

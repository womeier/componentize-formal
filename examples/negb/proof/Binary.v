From ReadFile Require Import ReadFile.
From Componentize.Checks Require Import ArtifactBytes.
From Componentize.Checks.artifacts.negb Extra Dependency "rocq-negb.comp.wasm" as artifact.
ReadFileBytes artifact As raw.
Definition certirocq_bytes := Eval vm_compute in wasm_bytes raw.

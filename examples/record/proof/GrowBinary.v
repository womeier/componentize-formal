From ReadFile Require Import ReadFile.
From Componentize.Checks Require Import ArtifactBytes.
From Componentize.Checks.artifacts.record Extra Dependency "rocq-grow.comp.wasm" as artifact.
ReadFileBytes artifact As raw.
Definition certirocq_bytes := Eval vm_compute in wasm_bytes raw.

(component
  (type $errors (instance (type $e (enum "out-of-memory" "out-of-range"))
    (export "error" (type (eq $e)))))
  (import "certirocq:abi/errors@0.1.0" (instance $abi (type $errors)))
  (alias export $abi "error" (type $def))
  (import "error" (type $error (eq $def)))
  (component $provider)
  (component $caller
    (type $errors (instance (type $e (enum "out-of-memory" "out-of-range"))
      (export "error" (type (eq $e)))))
    (import "certirocq:abi/errors@0.1.0" (instance $abi (type $errors)))
    (alias export $abi "error" (type $def))
    (import "error" (type $error (eq $def)))
    (type $sig (func (param "val" u64) (result (result u64 (error $error)))))
    (import "plus1" (func $inc (type $sig)))
    (core module $storage (memory (export "memory") 1))
    (core instance $s (instantiate $storage))
    (alias core export $s "memory" (core memory $mem))
    (core func $lower (canon lower (func $inc) (memory $mem)))
    (core module $client
      (import "s" "memory" (memory 1))
      (import "p" "inc" (func $inc (param i64 i32)))
      (func (export "run") (param i64) (result i32)
        local.get 0 i32.const 0 call $inc
        i32.const 0 i32.load8_u i32.eqz
        if
          i32.const 8 i64.load i32.const 0 call $inc
        end
        i32.const 0))
    (core instance $c (instantiate $client (with "s" (instance $s))
      (with "p" (instance (export "inc" (func $lower))))))
    (func (export "plus2") (type $sig) (canon lift (core func $c "run") (memory $mem))))
  (instance $p (instantiate $provider (with "certirocq:abi/errors@0.1.0" (instance $abi))
    (with "error" (type $error))))
  (instance $c (instantiate $caller (with "certirocq:abi/errors@0.1.0" (instance $abi))
    (with "error" (type $error)) (with "plus1" (func $p "plus1"))))
  (export "plus2" (func $c "plus2")))

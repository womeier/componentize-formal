;; componentize-formal generate wrote this from the world `w`:
;;
;;     export echo: func(s: string) -> result<string, error>
;;
;; It bridges two value representations. CertiRocq's: a bump allocator,
;; 4-byte cells, nullary constructors as immediates. The canonical
;; ABI's: a return area with a discriminant and a payload at fixed
;; offsets. Nothing here is chosen -- the offsets come from
;; bindgen/src/repr.rs and from the same layout code `wasm-tools`
;; validates the component with, so the two cannot disagree about
;; where a byte goes.
(module
  ;; The compiled module. The component instantiates the adapter with
  ;; the backend's instance, so every one of these resolves against its
  ;; exports and none is an import of the component itself. Names:
  ;; repr.rs `exports`.
  (import "rocq" "memory" (memory 1))
  (import "rocq" "mem_ptr" (global $mem_ptr (mut i32)))
  (import "rocq" "result" (global $result (mut i32)))
  (import "rocq" "out_of_mem" (global $out_of_mem (mut i32)))
  (import "rocq" "main_function" (func $main_function))
  (import "rocq" "table" (table $funcs 1 funcref))
  ;; Canonical UTF-8 input bytes use the same bump heap as the backend.
  ;; Canonical string lowering requests fresh storage aligned to 1. Keep the
  ;; backend's 4-byte alignment and enough space for its adapter reservation.
  (func $string_realloc (export "cabi_realloc") (param $old i32) (param $len i32) (param $align i32) (param $new i32) (result i32)
    (local $base i32) (local $end i64) (local $pages i32)
    (local.set $base (global.get $mem_ptr))
    (local.set $end (i64.and (i64.add (i64.add (i64.extend_i32_u (local.get $base)) (i64.extend_i32_u (local.get $new))) (i64.const 3)) (i64.const -4)))
    ;; Round the adapter-alignment slack and its entire frame into the page
    ;; count, without consuming that frame from the bump heap here.
    (if (i64.ge_u (i64.add (local.get $end) (i64.const 31)) (i64.const 4294901760)) (then unreachable))
    (local.set $pages (i32.wrap_i64 (i64.add (i64.shr_u (i64.add (local.get $end) (i64.const 31)) (i64.const 16)) (i64.const 1))))
    (if (i32.gt_u (local.get $pages) (memory.size)) (then
      (if (i32.eq (memory.grow (i32.sub (local.get $pages) (memory.size))) (i32.const -1)) (then unreachable))))
    (global.set $mem_ptr (i32.wrap_i64 (local.get $end)))
    (memory.copy (local.get $base) (local.get $old) (select (local.get $len) (local.get $new) (i32.lt_u (local.get $len) (local.get $new))))
    (local.get $base))

  ;; CertiRocq's Rstring_v requires data == descriptor + 8. Canonical
  ;; lowering need not have left any room before the input bytes.
  (func $box_string (param $src i32) (param $n i32) (result i32)
    ;; WitUtf8.t is a sig: [exist tag, string field, erased proof slot].
    ;; The payload of exist is the primitive descriptor, not the sig itself.
    (local $sig i32) (local $box i32)
    (if (i32.gt_u (local.get $n) (i32.const -21)) (then unreachable))
    (local.set $sig (call $string_realloc (i32.const 0) (i32.const 0)
      (i32.const 4) (i32.add (local.get $n) (i32.const 20))))
    (local.set $box (i32.add (local.get $sig) (i32.const 12)))
    (i32.store (local.get $sig) (i32.const 0))
    (i32.store offset=4 (local.get $sig) (local.get $box))
    (i32.store offset=8 (local.get $sig) (i32.const 1))
    (i32.store (local.get $box) (i32.add (local.get $box) (i32.const 8)))
    (i32.store offset=4 (local.get $box) (local.get $n))
    (if (local.get $n) (then
      (memory.copy (i32.add (local.get $box) (i32.const 8)) (local.get $src) (local.get $n))))
    (local.get $sig))

  ;; How the backend calls a closure body: (env, arg), with the result
  ;; left in `result`. Every Rocq function has type [i32; n] -> [] and
  ;; the backend builds those types in order, so this is index 2 --
  ;; repr.rs func_type_index.
  (type $closure (func (param i32 i32)))

  ;; result<string, error> in the canonical ABI: size 12, align 4, a 1-byte
  ;; discriminant at offset 0 and the payload at offset 4. `result`
  ;; declares ok before err, so ok = 0 and err = 1.
  (func $ok (param $ret i32) (param $val i32)
    (i32.store8 (local.get $ret) (i32.const 0))
    (i32.store offset=4 (local.get $ret) (i32.load (i32.load offset=4 (local.get $val))))
    (i32.store offset=8 (local.get $ret) (i32.load offset=4 (i32.load offset=4 (local.get $val)))))

  ;; The error half is an enum, so its payload is a bare discriminant:
  ;; out-of-memory = 0. An enum's case order *is* that
  ;; discriminant, which is why the package declaring it is versioned
  ;; (TODO.md#abi-package-version).
  (func $err (param $ret i32) (param $case i32)
    (i32.store8 (local.get $ret) (i32.const 1))
    (i32.store8 offset=4 (local.get $ret) (local.get $case)))

  ;; The canonical ABI flattens these into several core values --
  ;; a record into its fields', a sum into a discriminant and the
  ;; payload slots its two cases share:
  ;;
  ;; `s: WitUtf8.t` arrives in $s_ptr, $s_len.
  (func (export "echo") (param $s_ptr i32) (param $s_len i32) (result i32)
    (local $ret i32)
    (local $arg i32)
    (local $closure i32)

    ;; The return area and the boxed argument come off the same bump
    ;; pointer the backend allocates from, before `main_function` runs,
    ;; so the heap is still empty and the reservation cannot fail in
    ;; practice.
    ;;
    ;; 8-aligned because the host rejects a misaligned return area,
    ;; and `mem_ptr` is only 4-aligned in general (repr.rs:
    ;; 4-byte cells); reserving a multiple of 8 leaves it where the
    ;; backend wants it again.
    (global.set $mem_ptr
      (i32.and (i32.add (global.get $mem_ptr) (i32.const 7)) (i32.const -8)))
    (local.set $ret (global.get $mem_ptr))
    (local.set $arg (i32.add (local.get $ret) (i32.const 16)))
    (global.set $mem_ptr (i32.add (local.get $ret) (i32.const 24)))

    ;; Nothing bounds-checks what the adapter takes for itself, and a store
    ;; past the end of the memory would trap instead of answering. Reaching
    ;; here means there is no room for the return area at the bottom of a
    ;; fresh heap, which cannot be reported through a return area that does
    ;; not fit -- so it is the one failure with nowhere to go.
    (if (i32.gt_u (global.get $mem_ptr)
                  (i32.mul (memory.size) (i32.const 65536)))
      (then unreachable))

    ;; `main_function` runs the whole program and leaves the export
    ;; closure in `result`. It allocates, so it can be what
    ;; exhausts the memory.
    (call $main_function)
    ;; `out_of_mem` means the value in `result` was never written, so
    ;; this check is not optional.
    (if (global.get $out_of_mem)
      (then
        (call $err (local.get $ret) (i32.const 0))
        (return (local.get $ret))))
    (local.set $closure (global.get $result))

    ;; Closure layout: [tag, func_idx, env_ptr] in 4-byte cells, so the
    ;; environment is at offset 8 and the index at offset 4.
    ;; repr.rs CLOSURE_ENV_OFFSET, CLOSURE_FUNC_IDX_OFFSET.
    (call_indirect (type $closure)
      (i32.load offset=8 (local.get $closure))
      (call $box_string (local.get $s_ptr) (local.get $s_len))
      (i32.load offset=4 (local.get $closure)))

    ;; The call allocated its own result, so this is the last place
    ;; the flag can have been set.
    (if (global.get $out_of_mem)
      (then
        (call $err (local.get $ret) (i32.const 0))
        (return (local.get $ret))))

    ;; The first field of WitUtf8.t points to the UTF-8 data/length descriptor.
    (call $ok (local.get $ret) (global.get $result))
    (local.get $ret))
)

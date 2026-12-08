;; Preview 2 transport for a single JSON string member. Pass the original
;; UTF-8 string token through the generated Rocq export, preserving escapes.
(module
  (import "$root" "echo" (func $echo (param i32 i32 i32)))
  (import "wasi:http/types@0.2.8" "[method]incoming-request.consume" (func $consume (param i32 i32)))
  (import "wasi:http/types@0.2.8" "[method]incoming-body.stream" (func $stream (param i32 i32)))
  (import "wasi:io/streams@0.2.8" "[method]input-stream.blocking-read" (func $read (param i32 i64 i32)))
  (import "wasi:http/types@0.2.8" "[resource-drop]incoming-request" (func $drop_req (param i32)))
  (import "wasi:http/types@0.2.8" "[resource-drop]incoming-body" (func $drop_in (param i32)))
  (import "wasi:io/streams@0.2.8" "[resource-drop]input-stream" (func $drop_stream (param i32)))
  (import "wasi:io/error@0.2.8" "[resource-drop]error" (func $drop_err (param i32)))
  (import "wasi:http/types@0.2.8" "[constructor]fields" (func $fields (result i32)))
  (import "wasi:http/types@0.2.8" "[method]fields.append" (func $header (param i32 i32 i32 i32 i32 i32)))
  (import "wasi:http/types@0.2.8" "[constructor]outgoing-response" (func $response (param i32) (result i32)))
  (import "wasi:http/types@0.2.8" "[method]outgoing-response.set-status-code" (func $status (param i32 i32) (result i32)))
  (import "wasi:http/types@0.2.8" "[method]outgoing-response.body" (func $body (param i32 i32)))
  (import "wasi:http/types@0.2.8" "[static]response-outparam.set" (func $set (param i32 i32 i32 i32 i64 i32 i32 i32 i32)))
  (import "wasi:http/types@0.2.8" "[method]outgoing-body.write" (func $write (param i32 i32)))
  (import "wasi:io/streams@0.2.8" "[method]output-stream.blocking-write-and-flush" (func $flush (param i32 i32 i32 i32)))
  (import "wasi:io/streams@0.2.8" "[resource-drop]output-stream" (func $drop_out (param i32)))
  (import "wasi:http/types@0.2.8" "[static]outgoing-body.finish" (func $finish (param i32 i32 i32 i32)))
  (memory (export "memory") 34)
  ;; scratch 0..127; constants at 128; 1 MiB request at 256; host
  ;; blocking-read chunks / lowered Rocq results start in the second MiB.
  (data (i32.const 128) "content-typeapplication/json{\22response\22:}{}message")
  (global $hp (mut i32) (i32.const 1049000))
  (global $pos (mut i32) (i32.const 0))
  (global $end (mut i32) (i32.const 0))
  (func (export "cabi_realloc") (param $old i32) (param $oldlen i32) (param $align i32) (param $n i32) (result i32)
    (local $p i32) global.get $hp local.get $align i32.const 1 i32.sub i32.add i32.const 0 local.get $align i32.sub i32.and local.tee $p local.get $n i32.add global.set $hp
    local.get $p local.get $old local.get $oldlen local.get $n local.get $oldlen local.get $n i32.lt_u select memory.copy local.get $p)
  (func $res (result i32) i32.const 0 i32.load8_u if unreachable end i32.const 4 i32.load)
  (func $peek (result i32) global.get $pos global.get $end i32.lt_u if (result i32) global.get $pos i32.load8_u else i32.const -1 end)
  (func $next (result i32) call $peek global.get $pos i32.const 1 i32.add global.set $pos)
  (func $space loop $ws call $peek i32.const 32 i32.eq call $peek i32.const 9 i32.sub i32.const 1 i32.le_u i32.or call $peek i32.const 13 i32.eq i32.or if call $next drop br $ws end end)
  (func $hex (result i32) (local $x i32) call $next local.tee $x i32.const 48 i32.sub i32.const 9 i32.le_u if local.get $x i32.const 48 i32.sub return end
    local.get $x i32.const 32 i32.or i32.const 97 i32.sub local.tee $x i32.const 5 i32.gt_u if i32.const -1 return end local.get $x i32.const 10 i32.add)
  (func $u4 (result i32) (local $a i32)(local $x i32)(local $k i32) loop $digits call $hex local.tee $x i32.const 0 i32.lt_s if i32.const -1 return end
    local.get $a i32.const 4 i32.shl local.get $x i32.or local.set $a local.get $k i32.const 1 i32.add local.tee $k i32.const 4 i32.lt_u br_if $digits end local.get $a)
  (func $token (result i32) (local $c i32)(local $k i32)(local $start i32)
    call $space call $next i32.const 123 i32.ne if i32.const 0 return end call $space call $next i32.const 34 i32.ne if i32.const 0 return end
    loop $key call $next local.tee $c i32.const 92 i32.eq if call $next i32.const 117 i32.ne if i32.const 0 return end call $u4 local.set $c end
      local.get $c i32.const 171 local.get $k i32.add i32.load8_u i32.ne if i32.const 0 return end local.get $k i32.const 1 i32.add local.tee $k i32.const 7 i32.lt_u br_if $key end
    call $next i32.const 34 i32.ne if i32.const 0 return end call $space call $next i32.const 58 i32.ne if i32.const 0 return end call $space global.get $pos local.set $start
    call $next i32.const 34 i32.ne if i32.const 0 return end
    block $done loop $chars call $next local.tee $c i32.const 32 i32.lt_s if i32.const 0 return end local.get $c i32.const 34 i32.eq br_if $done
      local.get $c i32.const 92 i32.eq if call $next local.tee $c i32.const 117 i32.eq if call $u4 i32.const 0 i32.lt_s if i32.const 0 return end
        else local.get $c i32.const 34 i32.eq local.get $c i32.const 47 i32.eq i32.or local.get $c i32.const 92 i32.eq i32.or
          local.get $c i32.const 98 i32.eq i32.or local.get $c i32.const 102 i32.eq i32.or local.get $c i32.const 110 i32.eq i32.or local.get $c i32.const 114 i32.eq i32.or local.get $c i32.const 116 i32.eq i32.or i32.eqz if i32.const 0 return end end end br $chars end end
    global.get $pos local.get $start i32.sub local.set $k call $space call $next i32.const 125 i32.ne if i32.const 0 return end call $space global.get $pos global.get $end i32.ne if i32.const 0 return end
    local.get $start local.get $k i32.const 0 call $echo i32.const 0 i32.load8_u i32.eqz)
  (func $send (param $stream i32)(param $p i32)(param $n i32) (local $step i32)
    block $end loop $more local.get $n i32.eqz br_if $end local.get $n i32.const 4096 local.get $n i32.const 4096 i32.lt_u select local.set $step
      local.get $stream local.get $p local.get $step i32.const 64 call $flush i32.const 64 i32.load8_u if unreachable end
      local.get $p local.get $step i32.add local.set $p local.get $n local.get $step i32.sub local.set $n br $more end end)
  (func (export "wasi:http/incoming-handler@0.2.8#handle") (param $req i32)(param $out i32)
    (local $in i32)(local $stream i32)(local $status i32)(local $n i32)(local $p i32)(local $f i32)(local $r i32)(local $b i32)
    i32.const 256 global.set $pos i32.const 256 global.set $end i32.const 400 local.set $status
    local.get $req i32.const 0 call $consume call $res local.set $in local.get $in i32.const 0 call $stream call $res local.set $stream
    block $respond loop $chunks i32.const 1049000 global.set $hp local.get $stream i64.const 4096 i32.const 0 call $read
      i32.const 0 i32.load8_u if i32.const 4 i32.load8_u i32.eqz if i32.const 8 i32.load call $drop_err br $respond end
        call $token if i32.const 200 local.set $status i32.const 4 i32.load local.set $p i32.const 8 i32.load local.set $n end br $respond end
      i32.const 8 i32.load local.set $n global.get $end local.get $n i32.add i32.const 1048832 i32.gt_u if i32.const 413 local.set $status br $respond end
      global.get $end i32.const 4 i32.load local.get $n memory.copy global.get $end local.get $n i32.add global.set $end br $chunks end end
    local.get $stream call $drop_stream local.get $in call $drop_in local.get $req call $drop_req
    call $fields local.tee $f i32.const 128 i32.const 12 i32.const 140 i32.const 16 i32.const 0 call $header
    local.get $f call $response local.tee $r local.get $status call $status drop local.get $r i32.const 0 call $body call $res local.set $b
    local.get $out i32.const 0 local.get $r i32.const 0 i64.const 0 i32.const 0 i32.const 0 i32.const 0 i32.const 0 call $set
    local.get $b i32.const 0 call $write call $res local.set $stream
    local.get $status i32.const 200 i32.eq if local.get $stream i32.const 156 i32.const 12 call $send local.get $stream local.get $p local.get $n call $send local.get $stream i32.const 168 i32.const 1 call $send
    else local.get $stream i32.const 169 i32.const 2 call $send end
    local.get $stream call $drop_out local.get $b i32.const 0 i32.const 0 i32.const 0 call $finish))

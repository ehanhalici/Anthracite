#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_ast/syntax/ast.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/parser/block/blk_parse.sats"
#include "support/test_nat.hats"

(* Every "#\n" line parses to two nodes (the heading and its marker), so a
   document of MAX_NODES / 2 + 1 such lines needs one node more than the table
   may hold: the parse must stop with ParseNodeLimit, keep the text intact
   and the nodes built so far, and log "event=parse status=failed
   reason=node_limit" (the cmake wrapper checks that line). *)
macdef LINE_COUNT = MAX_NODES / 2 + 1

fun fill{n:nat} .<n>. (left: int(n), b: &Buf >> _): void =
    if left > 0 then (
        buf_push(b, 35);
        buf_push(b, 10);
        fill(left - 1, b)
    ) else
        ()

fun is_byte{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, e: int, v: int): bool =
    case+ doc_byte_in(d, test_nat(i), test_nat(e)) of
    | @{found = true, at = b} => ieq(b, v)
    | @{found = false, at = _} => false

(* Line k of the text is "#\n" at bytes 2k and 2k + 1. *)
fun text_intact{nD1,tD1,k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, len: int): bool =
    if left > 0 then (
        if is_byte(d, i, len, 35) andalso is_byte(d, i + 1, len, 10) then
            text_intact(left - 1, d, i + 2, len)
        else
            false
    ) else
        true

fn is_node_limit(status: ParseStatus): bool =
    case+ status of
    | ParseNodeLimit() => true
    | ParseTextRange() => false
    | ParseOk() => false

implement main0() = let
    val before = mem_live()
    val lines = LINE_COUNT
    val total = 2 * LINE_COUNT
    var src = buf_make(airlock_int(total))
    val () = fill(lines, src)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, src)
    val () = buf_free(src)
    val () = ast_parse_all(d)
    val status_ok = is_node_limit(doc_parse_status(d))
    val len_ok = ieq(doc_text_len(d), total)
    val nodes_ok = ieq(doc_nnodes(d), MAX_NODES)
    val dl = doc_text_len(d)
    val text_ok = text_intact(lines, d, 0, dl)
    val () = pending_work_publish(doc_free(d))
    val ok =
        status_ok andalso len_ok andalso nodes_ok andalso text_ok andalso ieq(before, mem_live())
    val () = println!(
        "event=parse_node_limit_contracts status=",
        status_ok,
        " length=",
        len_ok,
        " nodes=",
        nodes_ok,
        " text=",
        text_ok,
        " ok=",
        ok
    )
in
    if ok then () else exit(1)
end

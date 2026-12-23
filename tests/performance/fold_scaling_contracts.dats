#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "core_runtime/performance.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "ui_workspace/common/ui_common.sats"

fun fill{n:nat} .<n>. (remaining: int(n), text: &Buf >> Buf): void =
    if remaining > 0 then let
        val () = buffer_append_string(text, "# heading\nbody\n")
    in
        fill(remaining - 1, text)
    end else
        ()

fun owners{nD1,tD1:nat}{n:nat} .<n>. (remaining: int(n), d: !DocOf(nD1, tD1), index: Nat): bool =
    if remaining > 0 then let
        val line = index * 2
        val node = doc_line_node_foldable(d, line)
        val ok = (
            case+ node_ix(doc_node_count(d), node) of
            | @{found = false, at = _} => false
            | @{found = true, at = k} => is_kind(doc_node_kind_at(d, k), KH1)
        )
    in
        ok andalso owners(remaining - 1, d, index + 1)
    end else
        true

fun fill_checked(count: int, text: &Buf >> Buf): void = let
    val n = airlock_int(count)
in
    if n >= 0 then
        fill(n, text)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        anth_die_void()
    end
end

fun owners_checked{nD1,tD1:nat}(count: int, d: !DocOf(nD1, tD1)): bool = let
    val n = airlock_int(count)
in
    if n >= 0 then owners(n, d, 0) else false
end

fun check_count(count: int): int = let
    val before = mem_live()
    var text: Buf = buf_make(1)
    val () = fill_checked(count, text)
    var d: Doc = doc_open()
    val () = performance_reset()
    val length = buf_len(text)
    val () = doc_insert_buf(d, text)
    val () = doc_work_publish(d)
    val visits = performance_value(PERF_FOLD_NODE_VISITS)
    val bound = g0int2uint_int_ullint(doc_nnodes(d) + doc_region_count(d))
    val linear = visits <= bound andalso performance_value(PERF_FOLD_PREPARES) = 1ULL
    val ok = linear andalso ieq(doc_region_count(d), count) andalso owners_checked(count, d)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(text)
    val () = println!(
        "event=fold_scaling count=",
        count,
        " visits=",
        visits,
        " bound=",
        bound,
        " ok=",
        ok
    )
in
    if ok andalso ieq(before, mem_live()) then
        0
    else
        1
end

implement main0() = let
    val () = performance_enable(1)
    val errors = check_count(32) + (check_count(256) + check_count(2048))
in
    if igt(errors, 0) then exit(1) else ()
end

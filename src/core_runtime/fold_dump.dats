#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "flag.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/layout_engine.sats"
staload "core_runtime/fold_dump.sats"
staload "core_runtime/work_publish.sats"

fun dump_one_line{n,t:nat}(d: !DocOf(n, t), line: DocLineCount):<1> void = let
    val st = doc_line_start(d, line)
    val step = doc_line_extent(d, line)
    val ni = doc_line_node_foldable(d, line)
    val is_f = (if ni >= 0 then 1 else 0): CheckPassed
    val fend = (if ni >= 0 then doc_node_fold_end_at(d, ni) else 0): DocPos
in
    println!("L", line, ": st=", st, " step=", step, " fold=", is_f, " end=", fend)
end

(* The lines [line, n) of n <= DOC_LINE_MAX: the lines left are the measure. *)
fun dump_lines_from{nD1,tD1:nat}{l,nl:nat | l <= nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    line: int(l),
    n: int(nl)
):<1> void =
    if line < n then let
        val () = dump_one_line(d, line)
    in
        dump_lines_from(d, arith_add(line, 1), n)
    end else
        ()

fun test_toggle_one{n,t:nat}(d: !DocOf(n, t), line: DocLine):<1> void = let
    val ni = doc_line_node_foldable(d, line)
in
    if ni < 0 then
        ()
    else let
        val () = println!("--- TEST TOGGLE LINE ", line, " ---")
        val () = doc_toggle(d, ni)
        (* Stamps the line steps and folds the dump prints; the height is unused. *)
        val _ = doc_layout(d, 18)
        val () = println!("After fold: L", line, " coll=", toggle_int(doc_node_collapsed_at(d, ni)))
        val () = dump_one_line(d, line)
        val () = dump_one_line(d, arith_add(line, 1))
        val () = doc_toggle(d, ni)
        (* Stamps the line steps and folds the dump prints; the height is unused. *)
        val _ = doc_layout(d, 18)
        val () =
            println!("After unfold: L", line, " coll=", toggle_int(doc_node_collapsed_at(d, ni)))
        val () = dump_one_line(d, line)
        val () = dump_one_line(d, arith_add(line, 1))
    in
    end
end

fun test_toggles_from{nD1,tD1:nat}{l,nl:nat | l <= nl; nl <= DOC_LINE_MAX} .<nl-l>. (
    d: !DocOf(nD1, tD1),
    line: int(l),
    n: int(nl)
):<1> void =
    if line < n then let
        val () = test_toggle_one(d, line)
    in
        test_toggles_from(d, arith_add(line, 1), n)
    end else
        ()

fun test_hierarchy{n,t:nat}(d: !DocOf(n, t)):<1> void = let
    val n8 = doc_line_node_foldable(d, 8)
    val n10 = doc_line_node_foldable(d, 10)
in
    if n8 < 0 then
        ()
    else if n10 < 0 then
        ()
    else let
        val () = println!("=== TEST HIERARCHY (H1 and H2) ===")
        val () = doc_toggle(d, n10)
        (* Stamps the line steps and folds the dump prints; the height is unused. *)
        val _ = doc_layout(d, 18)
        val () = println!(
            "Step 1 (H2 folded): L10 coll=",
            toggle_int(doc_node_collapsed_at(d, n10)),
            " L11 step=",
            doc_line_extent(d, 11)
        )
        val () = doc_toggle(d, n8)
        (* Stamps the line steps and folds the dump prints; the height is unused. *)
        val _ = doc_layout(d, 18)
        val () = println!(
            "Step 2 (H1 folded): L8 coll=",
            toggle_int(doc_node_collapsed_at(d, n8)),
            " L9 step=",
            doc_line_extent(d, 9),
            " L10 step=",
            doc_line_extent(d, 10)
        )
        val () = doc_toggle(d, n8)
        (* Stamps the line steps and folds the dump prints; the height is unused. *)
        val _ = doc_layout(d, 18)
        val () = println!(
            "Step 3 (H1 unfolded): L8 coll=",
            toggle_int(doc_node_collapsed_at(d, n8)),
            " L9 step=",
            doc_line_extent(d, 9),
            " L10 coll=",
            toggle_int(doc_node_collapsed_at(d, n10)),
            " L11 step=",
            doc_line_extent(d, 11)
        )
        val () = doc_toggle(d, n10)
        (* Stamps the line steps and folds the dump prints; the height is unused. *)
        val _ = doc_layout(d, 18)
        val () = println!(
            "Step 4 (H2 unfolded): L10 coll=",
            toggle_int(doc_node_collapsed_at(d, n10)),
            " L11 step=",
            doc_line_extent(d, 11)
        )
    in
    end
end

fun fold_dump_body{nD1,tD1:nat}(d: !DocOf(nD1, tD1), path: string):<1> void = let
    (* Stamps the line steps and folds the dump prints; the height is unused. *)
    val _ = doc_layout(d, 18)
    val nlines = doc_nlines(d)
    val nnodes = doc_node_count(d)
    val () = println!("=== FOLD DUMP: ", path, " lines=", nlines, " nodes=", nnodes, " ===")
    val () = dump_lines_from(d, 0, nlines)
    val () = test_toggles_from(d, 0, nlines)
in
    test_hierarchy(d)
end

implement doc_fold_dump(path, note) = let
    var d: Doc = doc_open()
    val () = doc_load_note(d, path, note)
    val () = fold_dump_body(d, path)
in
    pending_work_publish(doc_free(d))
end

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_ast/folding/fold_region.sats"
staload "data_ast/syntax/ast_verify.sats"

fun node0_is_callout{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): bool =
    case+ node_ix(doc_node_count(d), 0) of
    | @{found = false, at = _} => false
    | @{found = true, at = k} => is_kind(doc_node_kind_at(d, k), KCallout)

fun verify(text: string, body_lines: int, end_line: int): int = let
    val before = mem_live()
    var d: Doc = doc_open()
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val () = ast_parse_all(d)
    var regions: FoldTable = fold_table_make(1)
    val () = fold_rejections_free(fold_region_build(d, regions))
    val count = fold_region_count(regions)
    val boundary =
        if igt(body_lines, 0) then (
            if count = 1 then let
                val row = fold_region_at(regions, 0)
            in
                ieq(row.owner, 0) andalso ieq(row.fend, end_line)
            end else
                false
        ) else
            count = 0
    val ok = boundary andalso node0_is_callout(d) andalso ieq(ast_verify(d), 0)
    val () = fold_table_free(regions)
    val () = pending_work_publish(doc_free(d))
in
    if ok andalso ieq(before, mem_live()) then
        0
    else
        1
end

implement main0() = let
    val no_body = verify("> [!NOTE] title\nnormal\n", 0, 1)
    val one = verify("> [!NOTE] title\n> one\nnormal\n", 1, 2)
    val many = verify("> [!NOTE] title\n> one\n> two\n> three\n\nnormal\n", 3, 4)
    val no_final_lf = verify("> [!NOTE] title\n> one\n> two", 2, 3)
    val empty_body = verify("> [!NOTE] title\n>\n> two\n>\nnormal\n", 3, 4)
    val indented = verify("  > [!NOTE] title\n  > one\n\t> two\nnormal\n", 2, 3)
    val errors = (no_body + one) + ((many + no_final_lf) + (empty_body + indented))
    val () = println!("event=callout_contracts errors=", errors)
in
    if igt(errors, 0) then exit(1) else ()
end

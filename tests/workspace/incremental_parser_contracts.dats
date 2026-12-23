#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/saturating.hats"
staload "ui_workspace/common/ui_common.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
staload "data_ast/parser/block/blk_parse.sats"
staload "data_ast/syntax/ast_dump.sats"
staload "data_ast/syntax/ast_verify.sats"
#include "support/test_nat.hats"

datatype EditCase =
      InsertText
    | InsertLine
    | DeleteByte
    | ReplaceByte

macdef FIXTURE_COUNT = 6

fun fixture(index: int): string =
    if ieq(index, 0) then
        "# Baslik\nTurkce İı\n"
    else if ieq(index, 1) then
        "- Ana\n  - Alt\n- Son\n"
    else if ieq(index, 2) then
        "# Heading **bold**\n\n[link](target)\n\n## Tail\nlast\n"
    else if ieq(index, 3) then
        "> [!NOTE] Title\n> one\n> two\n\n# Tail\n"
    else if ieq(index, 4) then
        "- first\n\n- second **strong**\n\ntext\n"
    else
        "# İ🙂\n\n```txt\nraw\n```\n\n# Son\n"

fun field_equal(name: string, index: int, actual: int, expected: int): bool = let
    val ok = ieq(actual, expected)
    val () =
        if ok then
            ()
        else
            println!(
                "event=field_mismatch node=",
                index,
                " field=",
                name,
                " actual=",
                actual,
                " expected=",
                expected
            )
in
    ok
end

fun node_pair_equal{nD1,tD1,nD2,tD2:nat}{ia,ib:nat | ia < nD1; ib < nD2}(
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    ia: int(ia),
    ib: int(ib),
    index: int
): bool =
    field_equal(
        "kind",
        index,
        kind_code(doc_node_kind_at(a, ia)),
        kind_code(doc_node_kind_at(b, ib))
    )
        andalso field_equal("start", index, doc_node_start_at(a, ia), doc_node_start_at(b, ib))
        andalso field_equal("end", index, doc_node_end_at(a, ia), doc_node_end_at(b, ib))
        andalso field_equal("depth", index, doc_node_depth_at(a, ia), doc_node_depth_at(b, ib))
        andalso field_equal("parent", index, doc_node_parent_at(a, ia), doc_node_parent_at(b, ib))
        (* Roots are traversed by SUBEND; NEXT_SIB is optional for parent=-1.
     Child sibling links, in contrast, are part of the traversal contract. *)
        andalso (ilt(doc_node_parent_at(a, ia), 0)
            orelse field_equal(
                "next_sib",
                index,
                doc_node_next_sib_at(a, ia),
                doc_node_next_sib_at(b, ib)
            ))
        andalso field_equal(
            "first_child",
            index,
            doc_node_first_child_at(a, ia),
            doc_node_first_child_at(b, ib)
        )
        andalso field_equal("subend", index, doc_node_subend_at(a, ia), doc_node_subend_at(b, ib))
        andalso field_equal("cstart", index, doc_node_cstart_at(a, ia), doc_node_cstart_at(b, ib))
        andalso field_equal("cend", index, doc_node_cend_at(a, ia), doc_node_cend_at(b, ib))
        andalso field_equal("aux", index, doc_node_aux_at(a, ia), doc_node_aux_at(b, ib))

(* A node index outside either table is a mismatch. *)
fun node_equal{nD1,tD1,nD2,tD2:nat}(a: !DocOf(nD1, tD1), b: !DocOf(nD2, tD2), index: int): bool =
    case+ node_ix(doc_node_count(a), airlock_int(index)) of
    | @{found = false, at = _} => false
    | @{found = true, at = ia} => (
            case+ node_ix(doc_node_count(b), airlock_int(index)) of
            | @{found = false, at = _} => false
            | @{found = true, at = ib} => node_pair_equal(a, b, ia, ib, index)
        )

fun nodes_equal{nD1,tD1,nD2,tD2:nat}{n:nat} .<n>. (
    left: int(n),
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    index: int
): bool =
    if left > 0 then
        node_equal(a, b, index) andalso nodes_equal(left - 1, a, b, index + 1)
    else
        true

fun nodes_equal_checked{nD1,tD1,nD2,tD2:nat}(
    count: int,
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2)
): bool = let
    val n = airlock_int(count)
in
    if n >= 0 then nodes_equal(n, a, b, 0) else false
end

fun compare{nD1,tD1:nat}(d: !DocOf(nD1, tD1), position: int, mode: int): int = let
    val length = doc_text_len(d)
    var source = buf_make(airlock_int(length))
    val copied = doc_slice_buf(d, 0, length, source)
    val () = buf_extend(source, copied)
    var reference: Doc = doc_open()
    val () = doc_insert_buf(reference, source)
    val () = ast_parse_all(reference)
    val count = doc_nnodes(d)
    val ok =
        ieq(count, doc_nnodes(reference))
            andalso nodes_equal_checked(count, d, reference)
            andalso ieq(ast_verify(d), 0)
            andalso ieq(ast_verify(reference), 0)
    val () =
        if ok then
            ()
        else
            println!("event=incremental_mismatch position=", position, " mode=", mode)
    val () = buf_free(source)
    val () = pending_work_publish(doc_free(reference))
in
    if ok then 0 else 1
end

fun insert_range(d: &Doc >> Doc, text: string, start: int, length: int): void =
    if igt(length, 0) then let
        (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
        val total = (
            case+ strlen_of(text) of
            | ~StrlenFits(k) => k
            | ~StrlenTooLong() => 0
        ): Sz
        var whole = buf_make(total)
        val () = buf_append(whole, c_str_ptr(text), total)
        var slice = buf_make(airlock_int(length))
        val held = (
            case+ buffer_append_sized(
                slice,
                whole,
                i32_clamped(llint_of_any_int(start)),
                i32_clamped(llint_of_any_int(length))
            ) of
            | RangeCopied() => true
            | RangeOutside() => false
        ): bool
        val () =
            if held then
                ()
            else
                println!("event=parser_case status=failed reason=range_outside_text start=", start)
        val copied = buf_len(slice)
        val () = doc_insert_buf(d, slice)
        val () = buf_free(slice)
        val () = buf_free(whole)
    in
    end else
        ()

fun split_case(text: string, split: int): int = let
    var d: Doc = doc_open()
    val () = insert_range(d, text, 0, split)
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => insert_range(d, text, split, n - split)
        | ~StrlenTooLong() => ()
    )
    val errors = compare(d, split, 0)
    val () = pending_work_publish(doc_free(d))
in
    errors
end

fun apply_edit(d: &Doc >> Doc, position: int, mode: EditCase): void = let
    val () = doc_set_caret_move(d, test_nat(position))
in
    case+ mode of
    | InsertText() => doc_insert(d, c_str_ptr("x"), 1)
    | InsertLine() => doc_insert(d, c_str_ptr("\n"), 1)
    | DeleteByte() => doc_delete_range(d, test_nat(position), test_nat(position + 1))
    | ReplaceByte() => let
            val () = doc_set_caret_extend(d, test_nat(position + 1))
        in
            doc_insert(d, c_str_ptr("x"), 1)
        end
end

fun edit_case(text: string, position: int, mode: EditCase, code: int): int = let
    var d: Doc = doc_open()
    val () = (
        case+ strlen_of(text) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(text), n)
        | ~StrlenTooLong() => ()
    )
    val () = apply_edit(d, position, mode)
    val errors = compare(d, position, code)
    val () = pending_work_publish(doc_free(d))
in
    errors
end

fun positions{n:nat} .<n>. (left: int(n), text: string, position: int, acc: int): int =
    if left > 0 then let
        val split = split_case(text, position)
        val inserted =
            edit_case(text, position, InsertText(), 1) + edit_case(text, position, InsertLine(), 2)
        val removed =
            edit_case(text, position, DeleteByte(), 3) + edit_case(text, position, ReplaceByte(), 4)
    in
        positions(left - 1, text, position + 1, acc + (split + (inserted + removed)))
    end else
        acc

fun fixtures{n:nat} .<n>. (left: int(n), index: int, acc: int): int =
    if left > 0 then let
        val text = fixture(index)
        val errors = (
            case+ strlen_of(text) of
            | ~StrlenFits(n) => positions(n + 1, text, 0, 0)
            | ~StrlenTooLong() => 1
        ): int
        val () = println!("event=incremental_fixture index=", index, " errors=", errors)
    in
        fixtures(left - 1, index + 1, acc + errors)
    end else
        acc

implement main0() = let
    val before = mem_live()
    val errors = fixtures(FIXTURE_COUNT, 0, 0)
    val ok = ieq(errors, 0) andalso ieq(before, mem_live())
    val () = println!("event=incremental_parser_contracts ok=", ok)
in
    if ok then () else exit(1)
end

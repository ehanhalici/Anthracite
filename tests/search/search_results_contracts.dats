#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/application/search_effects.sats"
staload "airlock.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "search/literal/literal_search.sats"
staload "search/results/search_results.sats"
staload "ui_workspace/common/ui_common.sats"

fun bytes(text: string): Buf = let
    var b = buf_make(0)
    val () = buffer_append_string(b, text)
in
    b
end

(* Word i of the buffer, or ~1 when the buffer is shorter: the oracle then differs from the expectation. *)
fun word_at{n:nat}(b: !BufN(n), index: int): int = let
    val [i:int] at = airlock_int(index)
in
    if at >= 0 then (
        if 4 * at + 4 <= bufn_capacity(b) then
            bufn_get32(b, at)
        else
            ~1
    ) else
        ~1
end

fun read_word(b: &Buf >> _, index: int): int = let
    val () = buf_index_var(b)
    val value = word_at(b, index)
    val () = buf_unindex_var(b)
in
    value
end

fun offsets(meta: &Buf >> _, jumps: &Buf >> _): bool =
    search_row_is_header(meta, 0)
        andalso ieq(read_word(jumps, SEARCH_JUMP_WORDS + SEARCH_JUMP_LINE), 1)
        andalso ieq(read_word(jumps, (2 * SEARCH_JUMP_WORDS) + SEARCH_JUMP_COLUMN), 7)

fun result_case(pf: !Ingress | pattern: LiteralPattern): int = let
    val source = bytes("İLK\nİĞNE iğne\nson")
    val path = bytes("group.md")
    var hits = buf_make(0)
    var meta = buf_make(0)
    var jumps = buf_make(0)
    var collapsed = buf_make(0)
    var empty = buf_make(0)
    var rows: natLte(200) = 0
    val first = search_append_matches(source, path, pattern, 3, hits, meta, jumps, rows)
    val positions = offsets(meta, jumps)
    val hdr_cnt = read_word(meta, SEARCH_RESULT_MATCH_LENGTH)
    val mapped =
        ieq(first.matches, 2) andalso ieq(rows, 3) andalso ieq(hdr_cnt, 2) andalso positions
    val next = search_next_result(meta, ~1, 1)
    val previous = search_next_result(meta, 1, ~1)
    val before = search_visible_count(meta, collapsed)
    val closed = search_toggle_group(meta, collapsed, 0)
    val hidden = search_visible_count(meta, collapsed)
    val missing = search_source_row(meta, collapsed, 1)
    val opened = search_toggle_group(meta, collapsed, 0)
    val after = search_visible_count(meta, collapsed)
    val child = search_source_row(meta, collapsed, 2)
    val no_group = search_toggle_group(meta, collapsed, 1)
    val none_neg = search_source_row(meta, collapsed, ~1)
    val none_far = search_source_row(meta, collapsed, 99)
    val empty_next = search_next_result(empty, 0, 1)
    val empty_count = search_visible_count(empty, collapsed)
    val empty_ok = ieq(empty_next, ~1) andalso ieq(empty_count, 0)
    val bounds = ieq(none_neg, ~1) andalso ieq(none_far, ~1) andalso empty_ok
    val good =
        bounds
            andalso mapped
            andalso ieq(next, 1)
            andalso ieq(previous, 2)
            andalso ieq(before, 3)
            andalso closed
            andalso ieq(hidden, 1)
            andalso ieq(missing, ~1)
            andalso opened
            andalso ieq(after, 3)
            andalso ieq(child, 2)
    val () = literal_pattern_free(pattern)
    val () = buf_free(source)
    val () = buf_free(path)
    val () = buf_free(empty)
    val () = buf_free(hits)
    val () = buf_free(meta)
    val () = buf_free(jumps)
    val () = buf_free(collapsed)
in
    if good andalso not(no_group) then 0 else 1
end

fun main_with(pf: !Ingress | ): void = let
    val before = mem_live()
    val query = bytes("iğne")
    val errors =
        case+ app_literal_pattern(pf | query, argument_at(1)) of
        | ~None_vt() => 1
        | ~Some_vt(pattern) => result_case(pf | pattern)
    val () = buf_free(query)
in
    if igt(errors, 0) orelse ine(before, mem_live()) then
        exit(1)
    else
        ()
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val () = main_with(pf | )
    prval () = ingress_close(pf)
in
    ()
end

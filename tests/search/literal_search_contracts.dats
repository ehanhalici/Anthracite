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
staload "os/fs.sats"
staload "os/cstr.sats"
staload "search/literal/literal_search.sats"
staload "ui_workspace/common/ui_common.sats"
staload "core_runtime/performance.sats"

fun bytes(text: string): Buf = let
    var result = buf_make(0)
    val () = buffer_append_string(result, text)
in
    result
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

fun checked(pattern: LiteralPattern, text: !Buf, count: int, first: int, finish: int): int = let
    var ranges = buf_make(0)
    val found = literal_collect(pattern, text, ranges, 32)
    val start = read_word(ranges, LITERAL_RANGE_START)
    val stop = read_word(ranges, ((found - 1) * LITERAL_RANGE_WORDS) + LITERAL_RANGE_FINISH)
    val () = literal_pattern_free(pattern)
    val () = buf_free(ranges)
in
    if ieq(found, count)
        andalso (ieq(count, 0) orelse (ieq(start, first) andalso ieq(stop, finish)))
    then
        0
    else
        1
end

fun check(
    pf: !Ingress | query: string,
    source: string,
    count: int,
    first: int,
    finish: int
): int = let
    val q = bytes(query)
    val text = bytes(source)
    val errors =
        case+ app_literal_pattern(pf | q, c_argv(1)) of
        | ~None_vt() => 1
        | ~Some_vt(pattern) => checked(pattern, text, count, first, finish)
    val () = buf_free(q)
    val () = buf_free(text)
in
    errors
end

fun cases(pf: !Ingress | ): int =
    check(pf | "i", "İIıi", 4, 0, 6)
        + check(pf | "ABA", "xababaY", 2, 1, 6)
        + check(pf | "ά", "ΆΛΦΑ άλφα", 2, 0, 11)
        + check(pf | "աբ", "ԱԲԳաբգ", 2, 0, 10)
        + check(pf | "ა", "Აა", 2, 0, 6)
        + check(pf | "𐐨", "𐐀𐐨", 2, 0, 8)
        + check(pf | "file:abc [[.*]]", "x file:abc [[.*]] y", 1, 2, 17)
        + check(pf | "A B", "A xx B\nA B", 1, 7, 10)
        + check(pf | "", "abc", 0, 0, 0)
        + check(pf | "ss", "ßẞ", 0, 0, 0)
        + check(pf | "ß", "ßẞ", 2, 0, 5)

(* Rejected requests answer ~1 (and log): a negative limit, one above the match limit. *)
fun rejected{l:int}(pf: !Ingress | limit: int(l)): int = let
    val q = bytes("a")
    val text = bytes("aaa")
    val errors =
        case+ app_literal_pattern(pf | q, c_argv(1)) of
        | ~None_vt() => 1
        | ~Some_vt(pattern) => let
                var ranges = buf_make(0)
                val found = literal_collect(pattern, text, ranges, limit)
                val () = literal_pattern_free(pattern)
                val () = buf_free(ranges)
            in
                if ieq(found, ~1) then 0 else 1
            end
    val () = buf_free(q)
    val () = buf_free(text)
in
    errors
end

fun main_with(pf: !Ingress | ): void = let
    val before = mem_live()
    val () = performance_enable(1)
    val () = performance_reset()
    val errors = cases(pf | ) + rejected(pf | ~1) + rejected(pf | 4097)
    val balanced = ieq(before, mem_live())
    val raw =
        performance_value(PERF_DOCUMENT_LOADS) = 0ULL
            andalso performance_value(PERF_AST_PARSES) = 0ULL
    val () = performance_enable(0)
    val () = println!("event=literal_search errors=", errors, " balanced=", balanced, " raw=", raw)
in
    if igt(errors, 0) orelse not(balanced) orelse not(raw) then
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

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"
staload "data_font/opentype/substitution/gsub_reverse.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_reverse_contracts.sats"
#include "font/opentype/substitution/gsub_reverse_holder.hats"

fun gsub_reverse_parse_t(b: !Buf, span: OtSpan, glyphs: int): GsubReverseRead = let
    val () = buf_index_borrow(b)
    val r = gsub_reverse_parse(b, span, glyphs)
    val () = buf_unindex_borrow(b)
in
    r
end

(* Current {5,6}, backtrack {2} then {1}, lookahead {7}, replacement {8,9}. *)
implement reverse_fixture() =
    ot_fixture_words(
        "0001 0014 0002 001C 0022 0001 0028 0002 0008 0009 0001 0002 0005 0006 0001 0001 0002 0001 0001 0001 0001 0001 0007"
    )

fun input(): [n:nat] BufN(n) = let
    val b = bufn_make(16)
    val () = bufn_set32(b, 0, 1)
    and () = bufn_set32(b, 1, 2)
    val () = bufn_set32(b, 2, 5)
    and () = bufn_set32(b, 3, 7)
in
    b
end

fun poke_third{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 12 then
        bufn_set32(b, 2, 6)
    else
        ()

fun poke_front{n:nat}(b: !BufN(n)): void =
    if bufn_capacity(b) >= 8 then
        (bufn_set32(b, 1, 1); bufn_set32(b, 0, 2))
    else
        ()

fun expect{n:nat}(
    b: !Buf,
    t: !GsubReverse,
    v: !BufN(n),
    count: int,
    start: int,
    output: int
): Nat = let
    val r = gsub_reverse_match(b, t, v, count, start)
in
    if r.matched andalso ieq(r.glyph, output) then
        0
    else
        1
end

fun miss{n:nat}(b: !Buf, t: !GsubReverse, v: !BufN(n), count: int, start: int): Nat = let
    val r = gsub_reverse_match(b, t, v, count, start)
in
    if not(r.matched) then 0 else 1
end

fun queries(b: !Buf, t: !GsubReverse): Nat = let
    val v = input()
    val good =
        expect(b, t, v, 4, 2, 8)
            + miss(b, t, v, 3, 2)
            + miss(b, t, v, 4, 1)
            + miss(b, t, v, 5, 2)
            + miss(b, t, v, 4, ~1)
            + miss(b, t, v, 4, 4)
    val () = poke_third(v)
    val second = expect(b, t, v, 4, 2, 9)
    val () = poke_front(v)
    val reversed = miss(b, t, v, 4, 2)
    val () = bufn_free(v)
in
    good + second + reversed
end

fun parsed(b: !Buf): Nat =
    case+ gsub_reverse_parse_t(b, ot_fixture_span(b), 10) of
    | ~ReverseRejected(e) => 1
    | ~ReverseAccepted(t) => let
            val errors: Nat = queries(b, t)
            val () = gsub_reverse_dispose(t)
        in
            errors
        end

fun no_context(): Nat = let
    val b = ot_fixture_words("0001 000C 0000 0000 0001 0001 0001 0001 0000")
    val errors = (
        case+ gsub_reverse_parse_t(b, ot_fixture_span(b), 2) of
        | ~ReverseRejected(e) => 1
        | ~ReverseAccepted(t) => let
                val v = bufn_make(4)
                val errors: Nat = expect(b, t, v, 1, 0, 1)
                val () = bufn_free(v)
                and () = gsub_reverse_dispose(t)
            in
                errors
            end
    ): Nat
    val () = buf_free(b)
in
    errors
end

implement reverse_test_context() = let
    val b = reverse_fixture()
    val errors: Nat = parsed(b) + no_context()
    val () = buf_free(b)
in
    errors
end

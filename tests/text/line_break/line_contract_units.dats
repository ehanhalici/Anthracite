#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_engine.sats"
staload "data_text/line_break/line_break_map.sats"
staload "text/line_break/line_contracts.sats"

fun copy{c,n,i:nat} .<n>. (n: int(n), b: !BufN(c), s: string, i: int(i)): void =
    if n = 0 then
        ()
    else if i < bufn_capacity(b) then let
        val () = bufn_set(b, i, cstr_byte(s, i))
    in
        copy(n - 1, b, s, i + 1)
    end else
        ()

fun fixture(s: string): DecodeResult = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))
in
    let
        val () = copy(n, bn, s, 0)
        var source = buf_index_close(bn)
        val () = buf_extend(source, n)
        val result = text_decode(source, n)
        val () = buf_free(source)
    in
        result
    end
end

fun differences{n,k:nat}{i:int} .<n>. (
    n: int(n),
    map: !LineBreakMapOf(k),
    want: string,
    i: int(i),
    errors: Nat
): Nat =
    if n = 0 then
        errors
    else let
        val @(found, boundary) = line_break_opt(map, i)
        val got =
            if found then
                line_break_code(boundary)
            else
                (0 - 1)
        val expected = (c_str_byte(want, i) - 48)
    in
        differences(n - 1, map, want, (i + 1), (errors + test_miss(ieq(got, expected))))
    end

fun check(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    db: !UnicodeDb,
    s: string,
    want: string
): Nat =
    case+ fixture(s) of
    | ~InvalidTextSpan() => 1
    | ~DecodedText(text) => let
            val n = scalar_count(text)
            val errors = (
                case+ line_boundaries(map, width, category, db, text) of
                | ~LineBoundariesRejected() => 1
                | ~LineBoundariesMade(actual) => let
                        val errors =
                            (let
                                val fuel = n + 1
                            in
                                if fuel >= 0 then
                                    differences(fuel, actual, want, 0, 0)
                                else
                                    1
                            end): Nat
                        val () = line_breaks_dispose(actual)
                    in
                        errors
                    end
            ): Nat
            val () = scalar_dispose(text)
            val () =
                if igt(errors, 0) then
                    println!("event=line_contract expected=", want, " errors=", (errors + (0)))
                else
                    ()
        in
            (errors
                + (test_miss(
                    case+ strlen_of(want) of
                    | ~StrlenFits(k) => ieq(k, n + 1)
                    | ~StrlenTooLong() => false
                )))
        end

implement line_contract_units(map, width, category, db) = let
    val baseline = mem_live()
    val a = check(map, width, category, db, "", "2")
    val b = check(map, width, category, db, "a\r\nb", "00022")
    val c = check(map, width, category, db, "a\nb", "0022")
    val d = check(map, width, category, db, "a\013b", "0022")
    val e = check(map, width, category, db, "ab", "0022")
    val f = check(map, width, category, db, "a b", "0022")
    val g = check(map, width, category, db, "a b", "0022")
    val h = check(map, width, category, db, "a b", "0012")
    val i = check(map, width, category, db, "a b", "0002")
    val j = check(map, width, category, db, "a⁠b", "0002")
    val k = check(map, width, category, db, "a​b", "0012")
    val l = check(map, width, category, db, "اَب", "0002")
    val m = check(map, width, category, db, "Şİ", "00002")
    val o = check(map, width, category, db, "🇹🇷🇦🇿", "00102")
    val q = check(map, width, category, db, "👩‍💻", "0002")
in
    (a
        + b
        + c
        + d
        + e
        + f
        + g
        + h
        + i
        + j
        + k
        + l
        + m
        + o
        + q
        + test_miss(ieq(mem_live(), baseline)))
end

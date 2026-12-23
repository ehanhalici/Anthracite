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
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "text/normalization/normalization_contracts.sats"
#include "./../../support/test_scalar_text.hats"
#include "./../../support/test_fill.hats"

fun provenance_invalid_fixture(): ScalarText = anth_die_box()

fun fixture(value: string): ScalarText = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val size = (
        case+ strlen_of(value) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    var bytes = buf_make(size + 1)
    val () = buf_append(bytes, c_str_ptr(value), size)
    val result = text_decode(bytes, size)
    val () = buf_free(bytes)
in
    case+ result of
    | ~DecodedText(text) => text
    | ~InvalidTextSpan() => provenance_invalid_fixture()
end

fun value_span{n:nat}(text: !ScalarTextOf(n), i: int, cp: int, start: int, finish: int): bool =
    scalar_value_is(text, i, cp)
        andalso scalar_start_is(text, i, start)
        andalso scalar_end_is(text, i, finish)

fun turkish_values{n:nat}(text: !ScalarTextOf(n)): bool =
    ieq(scalar_count(text), 3)
        andalso value_span(text, 0, 350, 0, 3)
        andalso value_span(text, 1, 32, 3, 4)
        andalso value_span(text, 2, 304, 4, 7)

fun arabic_values{n:nat}(text: !ScalarTextOf(n)): bool =
    ieq(scalar_count(text), 3)
        andalso value_span(text, 0, 1576, 0, 2)
        andalso value_span(text, 1, 1614, 4, 6)
        andalso value_span(text, 2, 1617, 2, 4)

fun split_ok{n:nat}(text: !ScalarTextOf(n)): bool =
    ieq(scalar_count(text), 2)
        andalso value_span(text, 0, 83, 0, 2)
        andalso value_span(text, 1, 807, 0, 2)

fun turkish(data: !NormalizationData): Nat = let
    val source = fixture("Ş İ")
    val result = normalization_apply(data, source, NFC())
    val unchanged = ieq(scalar_count(source), 5) andalso value_span(source, 0, 83, 0, 1)
    val () = scalar_dispose(source)
in
    case+ result of
    | ~CannotNormalize(error) => 1
    | ~NormalizedText(text) => let
            val valid = unchanged andalso turkish_values(text)
            val () = scalar_dispose(text)
        in
            test_miss(valid)
        end
end

fun arabic(data: !NormalizationData): Nat = let
    val source = fixture("بَّ")
    val result = normalization_apply(data, source, NFC())
    val () = scalar_dispose(source)
in
    case+ result of
    | ~CannotNormalize(error) => 1
    | ~NormalizedText(text) => let
            val valid = arabic_values(text)
            val () = scalar_dispose(text)
        in
            test_miss(valid)
        end
end

fun hangul(data: !NormalizationData): Nat = let
    val source = fixture("각")
    val result = normalization_apply(data, source, NFC())
    val () = scalar_dispose(source)
in
    case+ result of
    | ~CannotNormalize(error) => 1
    | ~NormalizedText(text) => let
            val valid = ieq(scalar_count(text), 1) andalso value_span(text, 0, 44033, 0, 9)
            val () = scalar_dispose(text)
        in
            test_miss(valid)
        end
end

fun decomposed(data: !NormalizationData): Nat = let
    val source = fixture("Ş")
    val result = normalization_apply(data, source, NFD())
    val () = scalar_dispose(source)
in
    case+ result of
    | ~CannotNormalize(error) => 1
    | ~NormalizedText(text) => let
            val valid = split_ok(text)
            val () = scalar_dispose(text)
        in
            test_miss(valid)
        end
end

fun long_bytes{c,n,i:nat | 1 + 2 * (i + n) <= c} .<n>. (
    n: int(n),
    bytes: !BufN(c),
    i: int(i)
): void =
    if n = 0 then
        ()
    else let
        val () = bufn_set(bytes, 1 + 2 * i, 204)
        val () = bufn_set(bytes, 2 + 2 * i, if ieq(i % 2, 0) then 149 else 128)
    in
        long_bytes(n - 1, bytes, i + 1)
    end

fun long_fixture(): ScalarText = let
    val bn = bufn_make(65537)
    val () = bufn_set(bn, 0, 113)
    val () = long_bytes(WORD16_SIGN_BIT, bn, 0)
    val bytes = buf_index_close(bn)
    val () = test_fill(bytes)
    val result = text_decode(bytes, 65537)
    val () = buf_free(bytes)
in
    case+ result of
    | ~DecodedText(text) => text
    | ~InvalidTextSpan() => provenance_invalid_fixture()
end

fun long_values{c,n:nat} .<n>. (n: int(n), text: !ScalarTextOf(c), i: int, acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val expected = if ile(i, 16384) then 768 else 789
        val correct = scalar_value_is(text, i, expected)
    in
        long_values(n - 1, text, (i + 1), (acc + test_miss(correct)))
    end

fun long_check{n:nat}(text: !ScalarTextOf(n)): Nat =
    if ieq(scalar_count(text), 32769) andalso scalar_value_is(text, 0, 113) then
        long_values(WORD16_SIGN_BIT, text, 1, 0)
    else
        1

fun long_marks(data: !NormalizationData): Nat = let
    val source = long_fixture()
    val result = normalization_apply(data, source, NFC())
    val () = scalar_dispose(source)
in
    case+ result of
    | ~CannotNormalize(error) => 1
    | ~NormalizedText(text) => let
            val errors: Nat = long_check(text)
            val () = scalar_dispose(text)
        in
            errors
        end
end

implement normalization_provenance_contracts(data) =
    turkish(data) + arabic(data) + hangul(data) + decomposed(data) + long_marks(data)

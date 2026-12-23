#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"
staload "text/normalization/normalization_fixture.sats"
staload "data_text/normalization/normalization_row.sats"
#include "./../../support/test_scalar_text.hats"

typedef StableScores = @{
    scalars = int,
    errors = Nat
}

fun check_form(
    data: !NormalizationData,
    input: !ScalarText,
    cp: int,
    form: NormalizationForm
): Nat =
    case+ normalization_apply(data, input, form) of
    | ~CannotNormalize(error) => 1
    | ~NormalizedText(actual) => let
            val valid = ieq(scalar_count(actual), 1) andalso scalar_value_is(actual, 0, cp)
            val () = scalar_dispose(actual)
        in
            test_miss(valid)
        end

fun check_scalar(data: !NormalizationData, cp: int): Nat = let
    val values = bufn_make(4)
    val () = bufn_set32(values, 0, airlock_int(cp))
    val input = scalar_text_of(values, bufn_make(4), bufn_make(4), 1, 0)
    val errors: Nat =
        check_form(data, input, cp, NFC())
            + check_form(data, input, cp, NFD())
            + check_form(data, input, cp, NFKC())
            + check_form(data, input, cp, NFKD())
    val () = scalar_dispose(input)
in
    errors
end

fun record_scalar(data: !NormalizationData, cp: int, scores: StableScores): StableScores = let
    val errors: Nat = check_scalar(data, cp)
    val () =
        if igt(errors, 0) andalso ilt(scores.errors, 8) then
            println!("event=normalization_stable_failure cp=", cp, " errors=", errors)
        else
            ()
in
    @{scalars = (scores.scalars + 1), errors = (scores.errors + errors)}
end

fun sweep{n,cp:nat | n + cp <= 1114112} .<n>. (
    n: int(n),
    data: !NormalizationData,
    mask: !BufN(1114112),
    cp: int(cp),
    scores: StableScores
): StableScores =
    if n = 0 then
        scores
    else let
        val test = normalization_scalar_valid(cp) andalso ieq(bufn_get(mask, cp), 0)
        val next: StableScores =
            if test then
                record_scalar(data, cp, scores)
            else
                scores
    in
        sweep(n - 1, data, mask, cp + 1, next)
    end

implement normalization_fixture_stable(data, mask) = let
    val before = mem_live()
    val scores = sweep(1114112, data, mask, 0, @{scalars = 0, errors = 0})
    val balanced = ieq(before, mem_live())
    val () = println!(
        "event=normalization_stable scalars=",
        scores.scalars,
        " checks=",
        scores.scalars * 4,
        " errors=",
        scores.errors,
        " balanced=",
        balanced
    )
in
    scores.errors + test_miss(balanced)
end

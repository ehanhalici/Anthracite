#include "font/native/text/native_pipeline_test.hats"
#include "support/test_errors.hats"
#include "./../../../support/test_scalar_text.hats"

fun view_ok{k:nat}(view: !ScalarTextOf(k)): bool =
    ieq(scalar_count(view), 1)
        andalso scalar_value_is(view, 0, 304)
        andalso scalar_start_is(view, 0, 4)
        andalso scalar_end_is(view, 0, 7)

fun nfc(n: !NormalizationData, text: !ScalarText): Nat =
    case+ normalization_apply_range(n, text, 3, 5, NFC()) of
    | ~CannotNormalize(e) => 1
    | ~NormalizedText(view) => let
            val ok = view_ok(view)
            val () = scalar_dispose(view)
        in
            if ok then 0 else 1
        end

fun invalid(n: !NormalizationData, text: !ScalarText, start: int, finish: int): Nat =
    case+ normalization_apply_range(n, text, start, finish, NFD()) of
    | ~CannotNormalize(e) => (
            case+ e.reason of
            | NormSourceReason() => 0
            | NormIoReason() => 1
            | NormHeaderReason() => 1
            | NormRangesReason() => 1
            | NormGraphReason() => 1
            | NormLengthReason() => 1
            | NormInternalReason() => 1
        )
    | ~NormalizedText(view) => let
            val () = scalar_dispose(view)
        in
            1
        end

fun empty(n: !NormalizationData, text: !ScalarText): Nat =
    case+ normalization_apply_range(n, text, 2, 2, NFD()) of
    | ~CannotNormalize(e) => 1
    | ~NormalizedText(view) => let
            val ok = ieq(scalar_count(view), 0)
            val () = scalar_dispose(view)
        in
            if ok then 0 else 1
        end

fun decoded(n: !NormalizationData, text: ScalarText): Nat = let
    val errors: Nat =
        nfc(n, text)
            + empty(n, text)
            + invalid(n, text, ~1, 2)
            + invalid(n, text, 3, 2)
            + invalid(n, text, 0, 6)
    val () = scalar_dispose(text)
in
    errors
end

implement pipeline_range_cases(assets) = let
    val+ NativeTextAssets(aux, w, l, e) = assets
    val+ NativeTextAux(base, s, b, br, m) = aux
    val+ NativeTextBase(data, n, mcm) = base
    val source = pipeline_bytes("Ş İ")
    val result: Nat =
        case+ text_decode(source, buf_len(source)) of
        | ~InvalidTextSpan() => 1
        | ~DecodedText(text) => decoded(n, text)
    val () = buf_free(source)
in
    result
end

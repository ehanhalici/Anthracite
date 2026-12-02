#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_engine.sats"

fun decomposed(
    data: !NormalizationData,
    text: !ScalarText,
    start: int,
    finish: int,
    scope: DecompositionScope
): NormalizationResult =
    case+ normalization_decompose_range(data, text, start, finish, scope) of
    | ~ExpansionRejected(e) => CannotNormalize(e)
    | ~ExpandedText(expanded) => (
            case+ normalization_order(data, expanded) of
            | ~OrderRejected(e) => CannotNormalize(e)
            | ~OrderedText(ordered) => NormalizedText(normalization_finish(ordered))
        )

fun composed(
    data: !NormalizationData,
    text: !ScalarText,
    start: int,
    finish: int,
    scope: DecompositionScope
): NormalizationResult =
    case+ normalization_decompose_range(data, text, start, finish, scope) of
    | ~ExpansionRejected(e) => CannotNormalize(e)
    | ~ExpandedText(expanded) => (
            case+ normalization_order(data, expanded) of
            | ~OrderRejected(e) => CannotNormalize(e)
            | ~OrderedText(ordered) => NormalizedText(normalization_compose(data, ordered))
        )

implement normalization_apply_range(data, text, start, finish, form) =
    case+ form of
    | NFC() => composed(data, text, start, finish, CanonicalScope())
    | NFD() => decomposed(data, text, start, finish, CanonicalScope())
    | NFKC() => composed(data, text, start, finish, CompatibilityScope())
    | NFKD() => decomposed(data, text, start, finish, CompatibilityScope())

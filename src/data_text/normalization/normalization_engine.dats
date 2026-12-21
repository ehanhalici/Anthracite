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

fn scope_of(form: NormalizationForm):<> DecompositionScope =
    case+ form of
    | NFC() => CanonicalScope()
    | NFD() => CanonicalScope()
    | NFKC() => CompatibilityScope()
    | NFKD() => CompatibilityScope()

fn finished(
    data: !NormalizationData,
    ordered: NormalText(1),
    form: NormalizationForm
):<1> ScalarText =
    case+ form of
    | NFC() => normalization_compose(data, ordered)
    | NFD() => normalization_finish(ordered)
    | NFKC() => normalization_compose(data, ordered)
    | NFKD() => normalization_finish(ordered)

fn normalized(
    data: !NormalizationData,
    expansion: NormalizationExpansion,
    form: NormalizationForm
):<1> NormalizationResult =
    case+ expansion of
    | ~ExpansionRejected(error) => CannotNormalize(error)
    | ~ExpandedText(expanded) =>
        case+ normalization_order(data, expanded) of
        | ~OrderRejected(error) => CannotNormalize(error)
        | ~OrderedText(ordered) => NormalizedText(finished(data, ordered, form))

implement normalization_apply(data, text, form) =
    normalized(data, normalization_decompose(data, text, scope_of(form)), form)

implement normalization_apply_range(data, text, start, finish, form) =
    normalized(data, normalization_decompose_range(data, text, start, finish, scope_of(form)), form)

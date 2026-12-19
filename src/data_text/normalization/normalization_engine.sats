staload "mem.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_bounds.sats"

datavtype NormalizationExpansion =
      ExpandedText of NormalText(0)
    | ExpansionRejected of NormalizationError

datavtype NormalizationOrdered =
      OrderedText of NormalText(1)
    | OrderRejected of NormalizationError

datavtype NormalizationResult =
      NormalizedText of ScalarText
    | CannotNormalize of NormalizationError

(* The scalars the expansion of the scalars [start, finish) of the text takes, or ~1 when the sum
   passes the allocation cap. *)
fun normalization_expanded_count_of{k,s,f:nat | s <= f; f <= k}(
    data: !NormalizationData,
    text: !ScalarTextOf(k),
    start: int(s),
    finish: int(f),
    scope: DecompositionScope
):<1> NormCount
fun normalization_decompose(
    data: !NormalizationData,
    text: !ScalarText,
    scope: DecompositionScope
):<1> NormalizationExpansion
fun normalization_order(data: !NormalizationData, text: NormalText(0)):<1> NormalizationOrdered
fun normalization_compose(data: !NormalizationData, text: NormalText(1)):<1> ScalarText
fun normalization_finish(text: NormalText(1)):<1> ScalarText
fun normalization_apply(
    data: !NormalizationData,
    text: !ScalarText,
    form: NormalizationForm
):<1> NormalizationResult
(* Half-open scalar range in the borrowed source. Only the normalization
   output is allocated; no intermediate scalar or UTF-8 copy is created.
   Original byte spans and the source's aggregate decode-error count survive. *)
fun normalization_apply_range(
    data: !NormalizationData,
    text: !ScalarText,
    start: int,
    finish: int,
    form: NormalizationForm
):<1> NormalizationResult
fun normalization_decompose_range(
    data: !NormalizationData,
    text: !ScalarText,
    start: int,
    finish: int,
    scope: DecompositionScope
):<1> NormalizationExpansion

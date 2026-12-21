staload "mem.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_hangul.sats"
staload "data_text/normalization/normalization_bounds.sats"

typedef SourceSpan = @{
    start = SourceOffset,
    finish = SourceOffset
}

datatype ExpansionAction =
      EmitScalar
    | ExpandMapping
    | ExpandHangul

fun normalization_expansion_action(
    kind: DecompositionKind,
    scope: DecompositionScope,
    hangul_count: HangulCount
):<> ExpansionAction

(* Expands one scalar into the t-scalar text at output, using stack (sw entries,
   sw >= 1) as the pending stack; returns the next output index, or ~1 when the
   expansion is rejected (stack, work budget or output columns exceeded). *)
fn normalization_expand_scalar
    {t,sw:nat | sw <= NORMALIZATION_WORK_BOUND + 1; 1 <= sw}
    {o:nat | o <= t}
    {ls:addr}
(
    data: !NormalizationData,
    scope: DecompositionScope,
    cp: UnicodeScalar,
    span: SourceSpan,
    text: !ScalarTextOf(t),
    stack: !arrayptr(UnicodeScalar, ls, sw),
    sw: int(sw),
    output: int(o)
):<1> [r:int | ~1 <= r; r <= t] int(r)

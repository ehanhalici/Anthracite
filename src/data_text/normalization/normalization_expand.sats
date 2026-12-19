staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_bounds.sats"

typedef SourceSpan = @{
    start = int,
    finish = int
}

datatype ExpansionAction =
      EmitScalar
    | ExpandMapping
    | ExpandHangul

fun normalization_expansion_action(
    kind: DecompositionKind,
    scope: DecompositionScope,
    hangul_count: int
):<> ExpansionAction

(* Expands one scalar into the t-scalar columns at output, using stack (sw words,
   sw >= 1) as the pending stack; returns the next output index, or ~1 when the
   expansion is rejected (stack, work budget or output columns exceeded). *)
fn normalization_expand_scalar
    {t,c,sw:nat |
        4 * sw <= c;
        sw <= NORMALIZATION_WORK_BOUND + 1;
        1 <= sw;
        t <= NORMALIZATION_EXPANDED_BOUND
    }
    {o:nat | o <= t}
(
    data: !NormalizationData,
    scope: DecompositionScope,
    cp: int,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    output: int(o)
):<1> [r:int | ~1 <= r; r <= t] int(r)

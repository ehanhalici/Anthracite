staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"

typedef ExpansionState = @{
    pending = int,
    output = int
}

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
): ExpansionAction
(* Expands one scalar into the t-scalar columns at output, using stack (sw words,
   sw >= 1) as the pending stack; returns the next output index, or ~1 when the
   expansion is rejected (stack, fuel or output columns exceeded). *)
fun normalization_expand_scalar{t,c,sw:nat | 4 * sw <= c; 1 <= sw}(
    data: !NormalizationData,
    scope: DecompositionScope,
    cp: int,
    span: SourceSpan,
    cols: !ScalarCols(t),
    t: int(t),
    stack: !BufN(c),
    sw: int(sw),
    output: int
): [r:int | r >= ~1] int(r)

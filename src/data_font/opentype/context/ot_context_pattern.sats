staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_context_rule_info{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    mode: OtContextMode
): OtContextPattern
fun ot_context_rule_parse{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    mode: OtContextMode
): OtContextPatternRead
(* The pattern's stored span is bound to the image once per rule. *)
fun ot_context_rule_validate{kind:int}{n:nat}(
    b: !BufN(n),
    pattern: OtContextPattern,
    encoding: OtContextEncoding,
    glyphs: int,
    lookups: int,
    domain: OtLayoutDomain(kind),
    remaining: &int >> _
): Option_vt(OtError)

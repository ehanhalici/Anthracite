staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The pattern of a rule: its word runs are compared with the span once, so the pattern carries them as
   facts; a rule whose words do not lie inside the span (never a validated one) is logged and read as the
   empty pattern. *)
fun ot_context_rule_info{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    mode: OtContextMode
):<1> OtContextPatternOf(n)
fun ot_context_rule_parse{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    mode: OtContextMode
):<1> OtContextPatternRead(n)
fun ot_context_rule_validate{kind:int}{n,m:nat | m <= n}(
    b: !BufN(n),
    pattern: OtContextPatternOf(m),
    encoding: OtContextEncoding,
    glyphs: OtGlyphCount,
    lookups: natLte(65535),
    domain: OtLayoutDomain(kind),
    remaining: &WorkLeft >> WorkLeft
):<1> Option_vt(OtError)

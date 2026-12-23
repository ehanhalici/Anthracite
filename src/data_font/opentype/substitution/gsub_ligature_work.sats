staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_ligature_types.sats"

(* The set of a slot below the count (the slot of a covered glyph: the coverage total is the count). *)
fun gsub_ligature_set_at{n,m,c,i:nat | m <= n; i < c}(
    b: !BufN(n),
    info: GsubLigatureInfoAt(m, c),
    index: int(i)
):<1> OtChild
(* The set opened in the image, once per query. *)
fun gsub_ligature_set_open{n:nat}(b: !BufN(n), set: OtChild):<1> GsubLigatureSetIn(n)
(* The rule at index of a set whose c rule offsets lie inside it: every read is proven. *)
fun gsub_ligature_rule_at
    {n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; c <= 65535; 2 + 2 * c <= l; i < c}
(b: !BufN(n), set: OtSpanAt(o, l), count: int(c), index: int(i)):<1> OtChildSzOf(n)
fun gsub_ligature_rule_open{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}(
    b: !BufN(n),
    rule: OtSpanAt(o, l)
):<1> GsubLigatureRuleIn(n)
(* Validates every rule of the subtable and raises maximum to the largest component count of them. *)
fun gsub_ligatures_validate_in{n,m:nat | m <= n}(
    b: !BufN(n),
    info: GsubLigatureInfoOf(m),
    remaining: &WorkLeft >> WorkLeft,
    maximum: &natLte(65535) >> natLte(65535)
):<1> Option_vt(OtError)

staload "foundation/arith.sats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/features/ot_feature_variations_types.sats"
staload "data_font/opentype/features/ot_feature_variations.sats"

(* Test holder of the unbound active-substitution query: the stored descriptor is bound to the image once per
   query (a validated one always binds, one that does not is logged and has no active substitution). *)
fun fvar_missing_child(): OtChild = @{kind = ChildMissing(), span = @{offset = 0, length = 0}}

(* The records lie inside the span (8 + 8*count <= length): each is a proven read. *)
fun fvar_find_active
    {n,o,l,c,m,i,k:nat | o + l <= n; o + l <= SZ_MAX; 8 + 8 * c <= l; i + m == c}
    .<m>.
(
    m: int(m),
    b: !BufN(n),
    span: OtSpanAt(o, l),
    count: int(c),
    coords: !BufN(k),
    axisCount: natLte(65535),
    i: int(i)
): OtChild =
    if m = 0 then
        fvar_missing_child()
    else let
        val cap = bufn_capacity(b)
        val csetOff = ot_u32_at(b, span, 8 + 8 * i)
        val substOff = ot_u32_at(b, span, 8 + 8 * i + 4)
        val cset = ot_child_at{n,o,l}(span, csetOff, 8 + 8 * count)
    in
        case+ ot_condition_set_eval_n(b, cset, coords, axisCount) of
        | ConditionHolds() => let
                val c = ot_child_at{n,o,l}(span, substOff, 8 + 8 * count)
            in
                @{kind = c.kind, span = c.span}
            end
        | ConditionFails() => fvar_find_active(m - 1, b, span, count, coords, axisCount, i + 1)
        | ConditionMalformed() => fvar_find_active(m - 1, b, span, count, coords, axisCount, i + 1)
    end

fun fvar_unbound(): OtChild = let
    val () = println!("event=feature_variations status=rejected reason=descriptor_outside_image")
in
    fvar_missing_child()
end

(* The records of a bound descriptor: its count fits the span in the division form. *)
fun fvar_active_in{n,o,l,k:nat | o + l <= n; o + l <= SZ_MAX}{c:nat}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    coords: !BufN(k),
    axisCount: natLte(65535)
): OtChild =
    if s.length < 8 then
        fvar_unbound()
    else if count > (s.length - 8) / 8 then
        fvar_unbound()
    else
        fvar_find_active(count, b, s, count, coords, axisCount, 0)

(* The descriptor is bound to the image once per query; a validated one always binds, one that
   does not is logged and has no active substitution. *)
fun ot_feature_variations_active_subst{n,k:nat}(
    b: !BufN(n),
    vinfo: OtFeatureVariationsInfo,
    coords: !BufN(k),
    axisCount: natLte(65535)
): OtChild = let
    val cap = bufn_capacity(b)
    val s = ot_span_lift(vinfo.span)
in
    if not(ot_span_in(bufn_len(b), s)) then
        fvar_unbound()
    else
        fvar_active_in(b, s, vinfo.count, coords, axisCount)
end

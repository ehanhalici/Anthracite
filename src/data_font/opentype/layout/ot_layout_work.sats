staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* Remaining reference work is a numeric capacity, not a processing mode. *)
fun ot_layout_charge(remaining: &int >> _, count: int): bool
fun ot_language_work{nb:nat}(
    b: !BufN(nb),
    span: OtSpan,
    features: int,
    remaining: &int >> _
): Option_vt(OtError)
fun ot_features_work{n:nat}(
    b: !BufN(n),
    info: &OtLayoutInfo,
    remaining: &int >> _
): Option_vt(OtError)
fun ot_scripts_work{n:nat}(
    b: !BufN(n),
    info: &OtLayoutInfo,
    remaining: &int >> _
): Option_vt(OtError)
fun ot_lookups_work{kind:int}{n:nat}(
    b: !BufN(n),
    info: &OtLayoutInfo,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    remaining: &int >> _
): Option_vt(OtError)
(* The same over the image while the table is parsed (every read a proven index). *)
fun ot_lookups_work_n{kind:int}{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities,
    remaining: &int >> _
): Option_vt(OtError)
fun ot_features_work_n{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    remaining: &int >> _
): Option_vt(OtError)
fun ot_scripts_work_n{n:nat}(
    b: !BufN(n),
    info: OtLayoutInfoOf(n),
    remaining: &int >> _
): Option_vt(OtError)
fun ot_language_work_n{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    features: int,
    remaining: &int >> _
): Option_vt(OtError)

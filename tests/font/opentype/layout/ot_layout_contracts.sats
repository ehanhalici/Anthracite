staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun layout_fixture(): Buf
fun layout_bytes(s: string): Buf
fun layout_tag(s: string): OtTag
fun layout_accept{kind:int}(
    b: !Buf,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): [r:nat | r <= 1] int(r)
fun layout_reject{kind:int}(
    b: !Buf,
    span: OtSpan,
    domain: OtLayoutDomain(kind),
    caps: OtGdefCapabilities
): [r:nat | r <= 1] int(r)
fun layout_test_structure(): [ne:nat] int(ne)
fun layout_test_selection(): [ne:nat] int(ne)
fun layout_test_flags(): [ne:nat] int(ne)
fun layout_test_sets(): [ne:nat] int(ne)
fun layout_test_capacity(): [ne:nat] int(ne)
fun layout_test_stress(): [ne:nat] int(ne)
fun layout_test_fallback(): [ne:nat] int(ne)
fun layout_test_extensions(): [ne:nat] int(ne)
fun layout_test_stages(): [ne:nat] int(ne)
fun layout_test_params(): [ne:nat] int(ne)

datatype LayoutTestFont =
      LayoutLatin
    | LayoutArabic

fun layout_test_font(path: string, font: LayoutTestFont): [ne:nat] int(ne)
fun layout_font_script(font: LayoutTestFont): OtTag
fun layout_font_plan_check{kind:int}{n,m,f:nat}(
    plan: !OtStagePlanAt(kind, n, m, f),
    font: LayoutTestFont,
    domain: OtLayoutDomain(kind)
): [ne:nat] int(ne)

staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

fun ot_language_validate{nb:nat}(b: !BufN(nb), span: OtSpan, features: int): Option_vt(OtError)
fun ot_script_select{nb:nat}(b: !BufN(nb), info: &OtLayoutInfo, tag: OtTag): OtChild
fun ot_language_default{nb:nat}(b: !BufN(nb), script: OtChild): OtChild
fun ot_language_named(b: !Buf, script: OtChild, tag: OtTag): OtChild
(* The same over the indexed image. *)
fun ot_language_info_in{n:nat}(b: !BufN(n), span: OtSpan): OtLanguageInfo

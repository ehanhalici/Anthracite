staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
fun ot_language_info(b: !Buf,span: OtSpan): OtLanguageInfo
fun ot_language_validate(b: !Buf,span: OtSpan,features: int): Option_vt(OtError)
fun ot_language_validate_in{nb:nat}(b: !BufN(nb),span: OtSpan,features: int): Option_vt(OtError)
fun ot_scripts_validate(b: !Buf,info: OtLayoutInfo): Option_vt(OtError)
fun ot_script_select(b: !Buf,info: OtLayoutInfo,tag: OtTag): OtChild
fun ot_script_select_in{nb:nat}(b: !BufN(nb),info: OtLayoutInfo,tag: OtTag): OtChild
fun ot_language_default(b: !Buf,script: OtChild): OtChild
fun ot_language_default_in{nb:nat}(b: !BufN(nb),script: OtChild): OtChild
fun ot_language_named(b: !Buf,script: OtChild,tag: OtTag): OtChild
(* The same over the indexed image. *)
fun ot_language_info_in{n:nat}(b: !BufN(n),span: OtSpan): OtLanguageInfo

staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The script list of a table inside the first m bytes of the image, read with an image of nb >= m bytes:
   the script found (or the default one) is a child of that image. *)
fun ot_script_select_of{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    scripts: OtRecordHeadOf(m),
    tag: OtTag
):<1> OtChildOf(m)
fun ot_language_default_of{nb,m:nat | m <= nb}(b: !BufN(nb), script: OtChildOf(m)):<1> OtChildOf(m)
fun ot_language_named_of{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    script: OtChildOf(m),
    tag: OtTag
):<1> OtChildOf(m)
(* The language system of a span inside the image: its head is a proven read once the length allows. *)
fun ot_language_info_in{nb,m:nat}{o,l:nat | o + l <= m; m <= nb}(
    b: !BufN(nb),
    span: OtSpanAt(o, l)
):<1> OtLanguageInfoOf(m)

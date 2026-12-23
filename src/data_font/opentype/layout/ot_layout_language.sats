staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"

(* The script list of a parsed table (its rows inside it) inside the first m bytes of the image, read
   with an image of nb >= m bytes: the script found (or the default one) is a child of that image. *)
fun ot_script_select_of{nb,m:nat | m <= nb}(
    b: !BufN(nb),
    scripts: OtRecordFitOf(m),
    tag: OtTag
):<1> OtChildOf(m)
fun ot_language_default_of{nb,m:nat | m <= nb}(b: !BufN(nb), script: OtChildOf(m)):<1> OtChildOf(m)
(* The child of a script as the language system it names (OtLanguageOf). *)
fun ot_language_of{m:nat}(child: OtChildOf(m)):<> OtLanguageOf(m)
(* The head of a present language system: every read is proven. *)
fun ot_language_info_n{n,o,l:nat | o + l <= n; 6 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l)
):<1> OtLanguageInfo

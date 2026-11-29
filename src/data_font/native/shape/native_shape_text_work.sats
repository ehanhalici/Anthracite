staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"

fun native_shape_text_compose{nb:nat}(
    b: !BufN(nb),
    info: SfntInfo,
    data: !NormalizationData,
    text: ScalarText
): ArabicMarkResult

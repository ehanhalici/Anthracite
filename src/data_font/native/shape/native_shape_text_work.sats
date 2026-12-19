staload "mem.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/arabic/marks/arabic_marks_types.sats"

(* The marks composed where the face maps the composed scalar (dir is the face's character map). *)
fun native_shape_text_compose(
    dir: !SfntCharMap,
    data: !NormalizationData,
    text: ScalarText
):<1> ArabicMarkResult

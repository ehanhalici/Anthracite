staload "data_font/resources/font.sats"

typedef FontDocumentMetrics = @{
    ascent = int,
    descent = int,
    height = int
}

fun font_document_metrics(f: !Font): FontDocumentMetrics
(* The larger of minimum and the face line height; a negative face height is logged and read as 0, so the
   result is a natural even for a minimum from the caller's plain int. *)
fun font_document_line_height(f: !Font, minimum: int): [h:nat] int(h)

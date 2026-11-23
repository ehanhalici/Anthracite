staload "data_font/resources/font.sats"
typedef FontDocumentMetrics = @{ascent=int,descent=int,height=int}
fun font_document_metrics(f: !Font): FontDocumentMetrics
(* The larger of minimum and the face line height (both caller-side plain ints, so the result stays int). *)
fun font_document_line_height(f: !Font,minimum: int): int

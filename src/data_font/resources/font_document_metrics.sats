staload "data_font/resources/font.sats"
staload "foundation/pixel.sats"

(* Screen coordinates: each face metric is at most 32768 units * FONT_PX_MAX over the units per
   em (>= 16 for a parsed face), the line metrics are PxNat, and the height is at most their sum. *)
typedef FontDocumentMetrics = @{
    ascent = PxNat,
    descent = PxNat,
    height = PxSumNat
}

fun font_document_metrics(f: !Font): FontDocumentMetrics
(* The larger of minimum and the face line height; a negative minimum from the caller's plain int
   reads as the face height. *)
fun font_document_line_height(f: !Font, minimum: int): [h:nat] int(h)
(* The same for a minimum that is a screen coordinate (font_line_h): a sum of screen coordinates. *)
fun font_document_line_px(f: !Font, minimum: PxSumNat): PxSumNat
(* The document's line height for a pane line height lh: the face's (font_document_line_px) when
   text is shaped, else lh itself. Everything that places, hits or moves along document lines
   asks this, so drawing and hit testing agree on the row. *)
fun font_pane_document_line_px(f: !Font, lh: PxSumNat): PxSumNat

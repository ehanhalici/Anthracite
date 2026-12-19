staload "data_font/resources/font.sats"
staload "foundation/pixel.sats"

(* Screen coordinates: each face metric is at most 32768 units * FONT_PX_MAX over the units per
   em (>= 16 for a parsed face), the line metrics are PxNat, and the height is at most one line
   metric and one face metric. *)
stadef DOCUMENT_LINE_PX_MAX = 20000000

typedef FontDocumentMetrics = @{
    ascent = PxNat,
    descent = PxNat,
    height = [h:nat | h <= DOCUMENT_LINE_PX_MAX] int(h)
}

fun font_document_metrics(f: !Font):<1> FontDocumentMetrics
(* The larger of minimum and the face line height; a negative minimum from the caller's plain int
   reads as the face height. *)
fun font_document_line_height(f: !Font, minimum: int):<1> [h:nat] int(h)
(* The same for a minimum that is a screen coordinate (font_line_h): a sum of screen coordinates. *)
fun font_document_line_px{m:nat | m <= PX_SUM_MAX}(
    f: !Font,
    minimum: int(m)
):<1> [h:nat | h <= max(m,DOCUMENT_LINE_PX_MAX)] int(h)
(* The document's line height for a pane line height lh: the face's (font_document_line_px) when
   text is shaped, else lh itself. Everything that places, hits or moves along document lines
   asks this, so drawing and hit testing agree on the row. *)
fun font_pane_document_line_px{m:nat | m <= PX_SUM_MAX}(
    f: !Font,
    lh: int(m)
):<1> [h:nat | h <= max(m,DOCUMENT_LINE_PX_MAX)] int(h)

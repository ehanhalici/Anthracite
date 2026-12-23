staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "mem.sats"

(* caret: the x of the source byte value; else the source byte nearest the x value (26.6). *)
typedef TextQuery = @{
    caret = bool,
    value = Nat
}

macdef QueryCaret(byte) = @{caret = true, value = ,(byte)}
macdef QueryClick(pixel) = @{caret = false, value = ,(pixel)}

(* The pixel (caret) or the source byte (click) found so far. The distance is 64 bits wide: the
   difference of two ints does not fit an int. *)

typedef TextHit = @{
    distance = llint,
    value = Nat
}

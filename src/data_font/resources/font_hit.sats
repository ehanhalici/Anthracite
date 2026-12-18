staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "mem.sats"

typedef TextQuery = @{
    caret = bool,
    value = int
}

macdef QueryCaret(byte) = @{caret = true, value = ,(byte)}
macdef QueryClick(pixel) = @{caret = false, value = ,(pixel)}

(* The distance is 64 bits wide: the difference of two ints does not fit an int. *)
typedef TextHit = @{
    distance = llint,
    value = int
}

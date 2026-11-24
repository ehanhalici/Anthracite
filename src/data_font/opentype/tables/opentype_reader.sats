staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
fun ot_span_valid(b: !Buf,span: OtSpan): bool
(* maxp.numGlyphs is uint16; valid glyph IDs stop at numGlyphs - 1. *)
fun ot_glyph_domain_valid(glyphs: int): bool
fun ot_rows_fit(span: OtSpan,header: int,count: int,stride: int): bool
(* Transition face kept for the glyph/ fixtures (no src caller): ~1 means the read is not inside the
   file. Parsers use ot_u16n / ot_u16_row / ot_word16. *)
fun ot_u16(b: !Buf,span: OtSpan,relative: int): [r:int | r >= ~1; r <= 65535] int(r)
fun ot_encoding_of(code: int): Option_vt(OtEncoding)
fun ot_error(reason: OtErrorReason,span: OtSpan): OtError
(* ~1 means the read is not inside the file or the value is outside the 31-bit domain;
   validated spans never produce it. *)
fun ot_u32(b: !Buf,span: OtSpan,relative: int): [r:int | r >= ~1; r <= 2147483647] int(r)
fun ot_optional_child(parent: OtSpan,relative: int,floor: int): OtChild
fun ot_child_valid(child: OtChild): bool
(* Proven readers of a span inside the image: the relative offset is a static fact of the
   span, so a read has no run-time check. ot_u32n answers ~1 only for a word with its top
   bit set, outside the supported 31-bit domain. *)
fun ot_u16n{n,o,l,r:nat | o + l <= n; r + 2 <= l}(b: !BufN(n),span: OtSpanAt(o,l),relative: int(r)): [v:nat | v <= 65535] int(v)
fun ot_u32n{n,o,l,r:nat | o + l <= n; r + 4 <= l}(b: !BufN(n),span: OtSpanAt(o,l),relative: int(r)): [v:int | v >= ~1; v <= 2147483647] int(v)
fun ot_s16n{n,o,l,r:nat | o + l <= n; r + 2 <= l}(b: !BufN(n),span: OtSpanAt(o,l),relative: int(r)): [v:int | v >= ~32768; v <= 32767] int(v)
fun ot_range_n{n,o,l,i:nat | o + l <= n; 4 + 6*i + 6 <= l}(b: !BufN(n),span: OtSpanAt(o,l),index: int(i)): @{first=natLte(65535),last=natLte(65535),value=natLte(65535)}
(* The span lies inside the first m bytes: one comparison per bound, the facts are the result's. *)
fun ot_span_in{m:nat}{o,l:int}(m: int(m),span: OtSpanAt(o,l)): bool(o >= 0 && l >= 0 && o <= m && l <= m - o)
(* A plain span (a public face's argument, a stored descriptor) as its indexed form; the
   lift carries no fact, ot_span_in establishes the bounds. *)
fun ot_span_lift(span: OtSpan): [o,l:int] OtSpanAt(o,l)
(* The child at relative offset r of a span: the rest of the span from r. A child at 0 is
   missing, one below floor, negative (a 32-bit offset outside the domain) or at/after the end
   invalid (both with the empty span). *)
fun ot_child_n{n,o,l:nat | o + l <= n}{r,f:int}(parent: OtSpanAt(o,l),relative: int(r),floor: int(f)): OtChildOf(n)
fun ot_midpoint{lo,hi:nat | lo < hi}(lo: int(lo),hi: int(hi)): [m:nat | lo <= m; m < hi] int(m)
(* A word at an offset that is not a static fact of the span (a row of a stride the font fixes, a
   field of a record the caller walks): one comparison against the span, and the caller rejects
   with its OtError when ok is false (the word is then 0, never a sentinel read). *)
fun ot_u16_row{n,o,l:nat | o + l <= n}(b: !BufN(n),span: OtSpanAt(o,l),at: int): OtWordRead
(* The same for a parse that still holds the image unindexed (plain face over ot_u16_row): the
   span is bound to the image and the word to the span by one comparison each; a word outside
   either is ok=false with the value 0, and the parse rejects with its OtError. *)
fun ot_word16(b: !Buf,span: OtSpan,at: int): OtWordRead

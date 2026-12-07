staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_span_valid{nb:nat}(b: !BufN(nb), span: OtSpan): bool
(* maxp.numGlyphs is uint16; valid glyph IDs stop at numGlyphs - 1. *)
fun ot_glyph_domain_valid(glyphs: int): bool
(* The one gate of a plain glyph count: the count itself inside 1..65535, 0 (never a valid count)
   for a count outside it. A caller tests the result above zero once and holds the range after. *)
fun ot_glyph_domain_of(glyphs: int):<> [g:int | 0 <= g; g <= 65535] int(g)
fun ot_rows_fit(span: OtSpan, header: int, count: int, stride: int): bool
fun ot_encoding_of(code: int): Option_vt(OtEncoding)
fun ot_error(reason: OtErrorReason, span: OtSpan): OtError
fun ot_optional_child(parent: OtSpan, relative: int, floor: int): OtChild
fun ot_child_valid(child: OtChild): bool
(* Proven readers of a span inside the image: the relative offset is a static fact of the
   span, so a read has no run-time check. ot_u32n answers ~1 only for a word with its top
   bit set, outside the supported 31-bit domain. *)
fun ot_u16n{n,o,l,r:nat | o + l <= n; r + 2 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
): [v:nat | v <= 65535] int(v)
fun ot_u32n{n,o,l,r:nat | o + l <= n; r + 4 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
): [v:int | v >= ~1; v <= 2147483647] int(v)
fun ot_s16n{n,o,l,r:nat | o + l <= n; r + 2 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
): [v:int | v >= ~32768; v <= 32767] int(v)
fun ot_range_n{n,o,l,i:nat | o + l <= n; 4 + 6 * i + 6 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    index: int(i)
): @{first = natLte(65535), last = natLte(65535), value = natLte(65535)}
(* A row of ranges after a head of h bytes (a bound descriptor stores its head). *)
fun ot_range_at_n{n,o,l,h,i:nat | o + l <= n; h + 6 * i + 6 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    head: int(h),
    index: int(i)
): @{first = natLte(65535), last = natLte(65535), value = natLte(65535)}
(* The span lies inside the first m bytes: one comparison per bound, the facts are the result's. *)
fun ot_span_in{m:nat}{o,l:int}(
    m: int(m),
    span: OtSpanAt(o, l)
): bool(o >= 0 && l >= 0 && o <= m && l <= m - o)
(* A plain span (a public face's argument, a stored descriptor) as its indexed form; the
   lift carries no fact, ot_span_in establishes the bounds. *)
fun ot_span_lift(span: OtSpan): [o,l:int] OtSpanAt(o, l)
(* The child at relative offset r of a span: the rest of the span from r. A child at 0 is
   missing, one below floor, negative (a 32-bit offset outside the domain) or at/after the end
   invalid (both with the empty span). *)
fun ot_child_n{n,o,l:nat | o + l <= n}{r,f:int}(
    parent: OtSpanAt(o, l),
    relative: int(r),
    floor: int(f)
): OtChildOf(n)
(* The same child for an offset and floor a parse computes at run time (a field of a record it walks):
   the comparisons are ot_child_n's, the offset is a number of the font, not a static fact. *)
fun ot_child_dyn{n,o,l:nat | o + l <= n}(
    parent: OtSpanAt(o, l),
    relative: int,
    floor: int
): OtChildOf(n)
fun ot_midpoint{lo,hi:nat | lo < hi}(lo: int(lo), hi: int(hi)): [m:nat | lo <= m; m < hi] int(m)
(* A word at an offset that is not a static fact of the span (a row of a stride the font fixes, a
   field of a record the caller walks): one comparison against the span, and the caller rejects
   with its OtError when ok is false (the word is then 0, never a sentinel read). *)
fun ot_u16_row{n,o,l:nat | o + l <= n}(b: !BufN(n), span: OtSpanAt(o, l), at: int): OtWordRead
(* Only the test fixtures call this now (src has no call site). The same for a parse that still holds the image unindexed (plain face over ot_u16_row): the
   span is bound to the image and the word to the span by one comparison each; a word outside
   either is ok=false with the value 0, and the parse rejects with its OtError. *)
fun ot_word16(b: !Buf, span: OtSpan, at: int): OtWordRead

(* ---- the proven twins: the span of the read lies in the first SZ_MAX bytes, so the offset sums
   add without a check; a stored descriptor that was bound to an image carries that fact in its
   type. The faces above stay for the callers whose span carries no such bound. ---- *)
fun ot_u16_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 2 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
): [v:nat | v <= 65535] int(v)
fun ot_u32_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 4 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
): [v:int | v >= ~1; v <= 2147483647] int(v)
fun ot_s16_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 2 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
): [v:int | v >= ~32768; v <= 32767] int(v)
(* A row of ranges after a head of h bytes. *)
fun ot_range_row_at{n,o,l,h,i:nat | o + l <= n; o + l <= SZ_MAX; h + 6 * i + 6 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    head: int(h),
    index: int(i)
): @{first = natLte(65535), last = natLte(65535), value = natLte(65535)}
(* ot_child_n for a span that lies in the first SZ_MAX bytes: the child does too. *)
fun ot_child_at{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}{r,f:int}(
    parent: OtSpanAt(o, l),
    relative: int(r),
    floor: int(f)
): OtChildSzOf(n)
fun ot_midpoint_at{lo,hi:nat | lo < hi; hi <= SZ_MAX}(
    lo: int(lo),
    hi: int(hi)
): [m:nat | lo <= m; m < hi] int(m)

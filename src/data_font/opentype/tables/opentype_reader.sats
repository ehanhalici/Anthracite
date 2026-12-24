staload "foundation/arith.sats"
staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

fun ot_encoding_of(code: natLte(65535)):<> Option_vt(OtEncoding)
(* The code a refusal's reason is reported with. *)
fun ot_reason_code(reason: OtErrorReason):<> [k:pos | k <= 9] int(k)
fun ot_error(reason: OtErrorReason, span: OtSpan):<> OtError
(* The span lies inside the first m bytes: one comparison per bound, the facts are the result's. *)
fun ot_span_in{m:nat}{o,l:nat}(m: int(m), span: OtSpanAt(o, l)):<> bool(o <= m && l <= m - o)
(* A stored descriptor as its indexed form: one name for its offset and one for its length, so
   ot_span_in can state its bounds. *)
fun ot_span_lift(span: OtSpan):<> [o,l:nat] OtSpanAt(o, l)
(* A word at an offset that is not a static fact of the span (a row of a stride the font fixes, a
   field of a record the caller walks): one comparison against the span, and the caller rejects
   with its OtError when ok is false (the word is then 0, never a sentinel read). *)
fun ot_u16_row{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}{a:int}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    at: int(a)
):<1> OtWordRead

(* ---- the proven readers: the span of the read lies in the first SZ_MAX bytes (an image of a
   BufN(n) with n <= SZ_MAX holds every span inside it there), so the offset sums add without a
   check; a read inside the span is an index the type checker proves, with no run-time check and
   no absent result. ot_u32_at answers ~1 only for a word with its top bit set, outside the
   supported 31-bit domain. The faces above serve the callers whose offsets are run-time numbers. ---- *)
fun ot_u16_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 2 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
):<1> [v:nat | v <= 65535] int(v)
fun ot_u32_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 4 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
):<1> [v:int | v >= ~1; v <= 2147483647] int(v)
fun ot_s16_at{n,o,l,r:nat | o + l <= n; o + l <= SZ_MAX; r + 2 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    relative: int(r)
):<1> [v:int | v >= ~32768; v <= 32767] int(v)
(* A row of ranges after a head of h bytes. *)
fun ot_range_row_at{n,o,l,h,i:nat | o + l <= n; o + l <= SZ_MAX; h + 6 * i + 6 <= l}(
    b: !BufN(n),
    span: OtSpanAt(o, l),
    head: int(h),
    index: int(i)
):<1> @{first = natLte(65535), last = natLte(65535), value = natLte(65535)}
(* The child at relative offset r of a span that lies in the first SZ_MAX bytes: the rest of the span
   from r, so the child does too. A child at 0 is missing, one below floor, negative (a 32-bit offset
   outside the domain) or at/after the end invalid (both with the empty span). *)
fun ot_child_at{n,o,l:nat | o + l <= n; o + l <= SZ_MAX}{r,f:int}(
    parent: OtSpanAt(o, l),
    relative: int(r),
    floor: int(f)
):<> OtChildSzOf(n)
(* The same child as a stored descriptor: the image is not named. *)
fun ot_optional_child{o,l:nat | o + l <= SZ_MAX}{r,f:int}(
    parent: OtSpanAt(o, l),
    relative: int(r),
    floor: int(f)
):<> OtChild
(* A stored child as a child of the image of n bytes, none when its span is not in the first m. *)
fun ot_child_bind{n:nat}{m:nat | m <= n}(m: int(m), c: OtChild):<> Option_vt(OtChildOf(n))
fun ot_midpoint_at{lo,hi:nat | lo < hi; hi <= SZ_MAX}(
    lo: int(lo),
    hi: int(hi)
):<> [m:nat | lo <= m; m < hi] int(m)

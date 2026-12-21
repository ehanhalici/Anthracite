#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"

(* int16 delta arithmetic is modulo 65536. A glyph ID is 0..65535 and the delta -32768..32767, so
   the sum with 65536 is positive: one natural remainder, no sign case. *)
implement gsub_delta_add(glyph, delta) = (glyph + (delta + 65536)) % 65536

(* The glyph rows lie inside the coverage span (head + 2*count <= length): each is a proven read. *)
fun list
    {nb,o,l,h,c,i,r:nat | o + l <= nb; o + l <= SZ_MAX; h + 2 * c <= l; i + r == c}
    {d:int | ~32768 <= d; d <= 32767}
    .<r>.
(
    r: int(r),
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    delta: int(d),
    glyphs: OtGlyphCount,
    i: int(i)
):<1> bool =
    if r = 0 then
        true
    else let
        val glyph = ot_u16_at(b, s, head + 2 * i)
    in
        if ige(gsub_delta_add(glyph, delta), glyphs) then
            false
        else
            list(r - 1, b, s, head, count, delta, glyphs, i + 1)
    end

fun ranges
    {nb,o,l,h,c,i,r:nat | o + l <= nb; o + l <= SZ_MAX; h + 6 * c <= l; i + r == c}
    {d:int | ~32768 <= d; d <= 32767}
    .<r>.
(
    r: int(r),
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    delta: int(d),
    glyphs: OtGlyphCount,
    i: int(i)
):<1> bool =
    if r = 0 then
        true
    else let
        val row = ot_range_row_at(b, s, head, i)
        val first = gsub_delta_add(row.first, delta)
        val width = (row.last - row.first) + 1
    in
        if ige(first, glyphs) orelse igt(first + width, glyphs) then
            false
        else
            ranges(r - 1, b, s, head, count, delta, glyphs, i + 1)
    end

(* A wrapped covered range necessarily contains glyph 65535, which cannot
   exist when maxp.numGlyphs itself is uint16. Lists may jump past that hole. *)
implement gsub_delta_valid{n,m}(b, c, delta, glyphs) =
    case+ c.encoding of
    | OtList() => list(c.list, b, c.span, c.head, c.list, delta, glyphs, 0)
    | OtRanges() => ranges(c.ranges, b, c.span, c.head, c.ranges, delta, glyphs, 0)

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/substitution/gsub_single_work.sats"

(* int16 delta arithmetic is modulo 65536, not a clamped/signed glyph ID. *)
fun delta_bad(): [r:int | r >= 0; r <= 65535] int(r) = let
    val () = println!("event=gsub_delta status=rejected reason=remainder_outside_word16")
in
    0
end

(* The remainder keeps the dividend's sign; a negative one is brought into 0..65535 by one modulus. *)
implement gsub_delta_add(glyph, delta) = let
    val r = airlock_int(imod(iadd(glyph, iadd(delta, WORD16_MODULUS)), WORD16_MODULUS))
in
    if r < 0 then
        (if r > ~65536 then r + 65536 else delta_bad())
    else if r < 65536 then
        r
    else
        delta_bad()
end

(* The glyph rows lie inside the coverage span (head + 2*count <= length): each is a proven read. *)
fun list{nb,o,l,h,c,i,r:nat | o + l <= nb; h + 2 * c <= l; i + r == c} .<r>. (
    r: int(r),
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    delta: int,
    glyphs: int,
    i: int(i)
): bool =
    if r = 0 then
        true
    else let
        val glyph = ot_u16n(b, s, head + 2 * i)
    in
        if ige(gsub_delta_add(glyph, delta), glyphs) then
            false
        else
            list(r - 1, b, s, head, count, delta, glyphs, i + 1)
    end

fun ranges{nb,o,l,h,c,i,r:nat | o + l <= nb; h + 6 * c <= l; i + r == c} .<r>. (
    r: int(r),
    b: !BufN(nb),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    delta: int,
    glyphs: int,
    i: int(i)
): bool =
    if r = 0 then
        true
    else let
        val row = ot_range_at_n(b, s, head, i)
        val first = gsub_delta_add(row.first, delta)
        val width = iadd(isub(row.last, row.first), 1)
    in
        if ige(first, glyphs) orelse igt(width, isub(glyphs, first)) then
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

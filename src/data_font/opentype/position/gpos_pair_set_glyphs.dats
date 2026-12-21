#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* The glyph word of each record, at the running offset of its record (the head word, then the
   records of stride bytes): a word outside the set is a set that ends early. After the last
   record the offset is less than one record past the set. *)
fun rows
    {bn,o,l,n,a,z:nat}
    {p:int | o + l <= bn; o + l <= SZ_MAX; a <= SZ_MAX + 40; z <= 34; ~1 <= p; p <= 65535}
    .<n>.
(
    n: int(n),
    b: !BufN(bn),
    s: OtSpanAt(o, l),
    stride: int(z),
    glyphs: OtGlyphCount,
    at: int(a),
    previous: int(p)
):<1> bool =
    if n = 0 then
        true
    else if at + 2 > s.length then
        false
    else let
        val gid = ot_u16_at(b, s, at)
    in
        if gid <= previous orelse gid >= glyphs then
            false
        else
            rows(n - 1, b, s, stride, glyphs, at + stride, gid)
    end

(* Per set: no allocation. *)
implement gpos_pair_set_glyphs{bn,o,l,c,z}(b, s, count, stride, glyphs) =
    rows(count, b, s, stride, glyphs, 2, ~1)

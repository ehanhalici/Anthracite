staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

(* A reverse-chaining subtable bound to the first m bytes of its image: its span inside them, its output
   array (after the offset oc) inside the span, its coverage cache bound to the same image. The output
   array follows the 10 head bytes and the b + l coverage offsets of the table; it holds c glyphs. *)
typedef GsubReverseInfoAt(m:int,b:int,l:int,c:int) = [o,ln,oc:nat |
    c >= 0;
    b >= 0;
    l >= 0;
    b <= 65535;
    l <= 65535;
    o + ln <= m;
    o + ln <= SZ_MAX;
    oc == 10 + 2 * (b + l);
    oc + 2 * c <= ln
] @{
    span = OtSpanAt(o, ln),
    back = int(b),
    look = int(l),
    output = int(oc),
    count = int(c),
    glyphs = OtGlyphCount
}

typedef GsubReverseInfoOf(m:int,b:int,l:int) = [c:nat] GsubReverseInfoAt(m, b, l, c)

(* The coverage of the replaced glyphs has the c slots of the output array (the parse compared the two
   counts), so the slot of a covered glyph is an output; the cache holds that coverage and those of the
   context rows. *)
datavtype GsubReverseOf(m:int) =
    | {b,l,c:nat} GsubReverseAt(m) of (
          GsubReverseInfoAt(m, b, l, c),
          OtCoverageBoundOf(m, c),
          OtCoverageCache(m, b + l + 1, b + l + 1)
      )

datavtype GsubReverseBoundRead(m:int) =
      ReverseBoundAccepted(m) of GsubReverseOf(m)
    | ReverseBoundRejected(m) of OtError

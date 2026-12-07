staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

(* A reverse-chaining subtable bound to the first m bytes of its image: its span inside them, its output
   array (after the offset oc) inside the span, its coverage cache bound to the same image. The output
   array follows the 10 head bytes and the b + l coverage offsets of the table. *)
typedef GsubReverseInfoOf(m:int,b:int,l:int) = [o,ln,oc,c:nat |
    b >= 0;
    l >= 0;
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
    glyphs = int
}

datavtype GsubReverseOf(m:int) =
    | {b,l:nat} GsubReverseAt(m) of (
          GsubReverseInfoOf(m, b, l),
          OtCoverageCache(m, b + l + 1, b + l + 1)
      )

datavtype GsubReverseBoundRead(m:int) =
      ReverseBoundAccepted(m) of GsubReverseOf(m)
    | ReverseBoundRejected(m) of OtError

(* The box holds the image length m it was bound to, compared once per query with the image it is read
   with (a holder that carries m in its type reads with no comparison). *)
datavtype GsubReverse =
    | {m:nat} GsubReverse of (int(m), GsubReverseOf(m))

datavtype GsubReverseRead =
      ReverseAccepted of GsubReverse
    | ReverseRejected of OtError

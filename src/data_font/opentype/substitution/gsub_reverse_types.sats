staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"

(* A reverse-chaining subtable bound to the first m bytes of its image (image = m): its span inside them, its
   output array (after the offset oc) inside the span, its coverage cache bound to the same image. *)
typedef GsubReverseInfoOf(m:int,b:int,l:int) = [o,ln,oc,c:nat | o + ln <= m; oc + 2 * c <= ln] @{
    image = int(m),
    span = OtSpanAt(o, ln),
    back = int(b),
    look = int(l),
    output = int(oc),
    count = int(c),
    glyphs = int
}

datavtype GsubReverse =
    | {m,b,l:nat} GsubReverse of (
          GsubReverseInfoOf(m, b, l),
          OtCoverageCache(m, b + l + 1, b + l + 1)
      )

datavtype GsubReverseRead =
      ReverseAccepted of GsubReverse
    | ReverseRejected of OtError

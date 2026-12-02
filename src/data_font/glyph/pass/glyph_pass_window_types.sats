staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

(* Two uint32 columns of one capacity c; n slots fit them (4*n <= c) and c is a size, proven once when the
   window is built. *)
datavtype GlyphContextWindow =
    {n,c:nat | 4 * n <= c; c <= SZ_MAX} GlyphContextWindow of (
        BufN(c),
        BufN(c),
        OtContextLimits,
        int(n)
    )

datatype GlyphWindowStatus =
      WindowReady
    | WindowSkipped
    | WindowDomain
    | WindowReference
    | WindowCapacity

typedef GlyphWindowSpan = @{
    status = GlyphWindowStatus,
    start = int,
    count = int,
    input = int
}

datavtype GlyphWindowRead =
      WindowAllocated of GlyphContextWindow
    | WindowRejected of GlyphWindowStatus

typedef GlyphWindowSelection = @{
    flags = OtLookupFlags,
    set = int,
    selection = GlyphSelection
}

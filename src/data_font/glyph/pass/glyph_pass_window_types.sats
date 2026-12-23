staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"

(* The back, input and look runs of a window (or of a subtable inside it), typed. *)
typedef GlyphWindowLimits(b:int,i:int,l:int) = @{
    back = int(b),
    input = int(i),
    look = int(l)
}

(* The glyph words (a uint32 column of c bytes, 4*(b+i+l) <= c) and the node ids (a typed column) of the
   b + i + l slots of the window's limits; c is a size, proven once when the window is built. A node id is a
   natural where it is written, so a read of a slot needs no check. *)
datavtype GlyphContextWindow =
    {b,i,l,c:nat |
        1 <= i;
        b <= 65535;
        i <= 65535;
        l <= 65535;
        4 * (b + i + l) <= c;
        c <= SZ_MAX
    } GlyphContextWindow of (
        BufN(c),
        arrayptr(Nat, b + i + l),
        GlyphWindowLimits(b, i, l),
        int(b + i + l)
    )

datatype GlyphWindowStatus =
      WindowReady
    | WindowSkipped
    | WindowDomain
    | WindowReference
    | WindowCapacity

(* The slots a gathered window filled; the input run p is in the type, so a match over the span is known to
   take at most p of them. *)
typedef GlyphWindowSpanOf(p:int) = @{
    status = GlyphWindowStatus,
    start = Sz,
    count = Sz,
    input = int(p)
}

typedef GlyphWindowSpan = [p:nat | p <= SZ_MAX] GlyphWindowSpanOf(p)

datavtype GlyphWindowRead =
      WindowAllocated of GlyphContextWindow
    | WindowRejected of GlyphWindowStatus

typedef GlyphWindowSelection = @{
    flags = OtLookupFlags,
    set = natLte(65535),
    selection = GlyphSelection
}

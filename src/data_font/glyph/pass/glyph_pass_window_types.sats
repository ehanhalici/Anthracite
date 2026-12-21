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

(* Two uint32 columns of one capacity c; the b + i + l slots of the window's limits fit them
   (4*(b+i+l) <= c) and c is a size, proven once when the window is built. *)
datavtype GlyphContextWindow =
    {b,i,l,c:nat |
        1 <= i;
        b <= 65535;
        i <= 65535;
        l <= 65535;
        4 * (b + i + l) <= c;
        c <= SZ_MAX
    } GlyphContextWindow of (BufN(c), BufN(c), GlyphWindowLimits(b, i, l), int(b + i + l))

datatype GlyphWindowStatus =
      WindowReady
    | WindowSkipped
    | WindowDomain
    | WindowReference
    | WindowCapacity

typedef GlyphWindowSpan = @{
    status = GlyphWindowStatus,
    start = Sz,
    count = Sz,
    input = Sz
}

datavtype GlyphWindowRead =
      WindowAllocated of GlyphContextWindow
    | WindowRejected of GlyphWindowStatus

typedef GlyphWindowSelection = @{
    flags = OtLookupFlags,
    set = natLte(65535),
    selection = GlyphSelection
}

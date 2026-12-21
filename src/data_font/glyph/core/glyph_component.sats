staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/sfnt/sfnt.sats"

datatype ComponentOffset =
      ScaledOffset
    | UnscaledOffset

(* The two placement arguments are 8- or 16-bit values, signed or not: first and second are
   inside -32768 .. 65535 whichever the flags say. *)
typedef ComponentPlacementOf(a:int,c:int) = @{
    points = bool,
    first = int(a),
    second = int(c),
    mode = ComponentOffset
}

typedef ComponentPlacement =
    [a,c:int | ~32768 <= a; a <= 65535; ~32768 <= c; c <= 65535] ComponentPlacementOf(a, c)

(* A component's transform as FreeType holds it (TT_Load_Composite_Glyph): each F2Dot14 word
   times 4, 16.16 fixed point (65536 is 1); the identity when the record has none. *)
typedef Fixed1616 = [v:int | ~131072 <= v; v <= 131068] int(v)

typedef GlyphMatrix = @{
    xx = Fixed1616,
    xy = Fixed1616,
    yx = Fixed1616,
    yy = Fixed1616
}

(* Whether the record has a transform (WE_HAVE_A_SCALE, WE_HAVE_AN_XY_SCALE or WE_HAVE_A_2X2:
   FreeType's have_scale). *)
datatype ComponentScale =
      ComponentUnscaled
    | ComponentScaled

(* A component record: its glyph index is a 16-bit word (below the glyph count it was read under).
   Read at p of a glyph of l bytes, its next record starts at next, past p and inside the glyph:
   both facts of the type. *)
typedef GlyphComponent = [g,q:nat | g <= 65535] @{
    glyph = int(g),
    placement = ComponentPlacement,
    matrix = GlyphMatrix,
    scale = ComponentScale,
    next = int(q),
    more = bool,
    use_metrics = bool,
    round_grid = bool,
    instructions = bool
}

typedef GlyphComponentOf(p:int,l:int) = [g,q:nat | g <= 65535; p < q; q <= l] @{
    glyph = int(g),
    placement = ComponentPlacement,
    matrix = GlyphMatrix,
    scale = ComponentScale,
    next = int(q),
    more = bool,
    use_metrics = bool,
    round_grid = bool,
    instructions = bool
}

datavtype ComponentReadOf(p:int,l:int) =
      ParsedComponent of GlyphComponentOf(p, l)
    | InvalidComponent

(* The component record at p of the glyph bytes o .. o+l inside the image b (n bytes):
   a record that leaves the glyph, mixes the scale flags or names a glyph outside glyphs is
   invalid. Every read is a proven offset. *)
fun glyph_component_read{c,o,l,p,g:nat | o + l <= c; o + l <= SZ_MAX; p <= l}(
    b: !BufN(c),
    o: int(o),
    l: int(l),
    p: int(p),
    glyphs: int(g)
):<1> ComponentReadOf(p, l)

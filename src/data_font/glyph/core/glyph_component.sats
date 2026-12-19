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

typedef GlyphMatrix = @{
    xx = double,
    xy = double,
    yx = double,
    yy = double
}

typedef GlyphTransform = @{
    matrix = GlyphMatrix,
    dx = double,
    dy = double
}

(* A component record: its glyph index is a 16-bit word (below the glyph count it was read under).
   Read at p of a glyph of l bytes, its next record starts at next, past p and inside the glyph:
   both facts of the type. *)
typedef GlyphComponent = [g,q:nat | g <= 65535] @{
    glyph = int(g),
    placement = ComponentPlacement,
    matrix = GlyphMatrix,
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
fun glyph_identity():<> GlyphTransform
fun glyph_matrix_point(matrix: GlyphMatrix, x: double, y: double):<> @(double, double)
fun glyph_component_transform(parent: GlyphTransform, child: GlyphComponent):<> GlyphTransform

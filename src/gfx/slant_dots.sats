(* A slanted stroke of squares, where a pixel of the program is one of the screen: both drawing backends
   (rend_slant, gfx/gfx.sats). *)
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"

(* m of the stroke's n squares are left to draw. *)
fun slant_dots{n:nat | n <= PX_MAX}{m:nat | m <= n}(
    r: !Rend,
    x: SlantPlace,
    y: SlantPlace,
    way: Slant,
    n: int(n),
    m: int(m),
    thick: WindowH,
    c: uint
):<1> void

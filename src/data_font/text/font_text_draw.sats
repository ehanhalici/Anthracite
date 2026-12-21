staload "foundation/pixel.sats"
staload "mem.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"

(* Every call returns the pixel width of the text, a screen coordinate (PxNat: a line wider than that is refused
   when it is shaped). A request that cannot be served (invalid
   source, no native session, layout failure) logs a rejection line and returns 0; the draw functions never
   return a negative or ~1 value. *)
fun font_draw(f: !Font, r: !Rend, x: int, y: int, p: ptr, n: int, c: uint):<1> PxNat
fun font_draw_buf(f: !Font, r: !Rend, x: int, y: int, b: !Buf, n: int, c: uint):<1> PxNat
fun font_draw_at(f: !Font, r: !Rend, x: int, y: int, b: !Buf, i: int, n: int, c: uint):<1> PxNat
fun font_draw_scaled_buf(
    f: !Font,
    r: !Rend,
    x: int,
    y: int,
    b: !Buf,
    n: int,
    c: uint,
    snum: [k:pos] int(k),
    sden: [k:pos] int(k)
):<1> PxNat
fun font_width(f: !Font, r: !Rend, p: ptr, n: int):<1> PxNat
fun font_width_buf(f: !Font, r: !Rend, b: !Buf, n: int):<1> PxNat
(* The width of b[0, n) at the size font_draw_scaled_buf draws it (snum / sden of the
   current size, under the same pixel window), so a scaled text is measured as it is drawn. *)
fun font_width_scaled_buf{k:nat}{a,d:pos}(
    f: !Font,
    r: !Rend,
    b: !Buf,
    n: int(k),
    snum: int(a),
    sden: int(d)
):<1> PxNat

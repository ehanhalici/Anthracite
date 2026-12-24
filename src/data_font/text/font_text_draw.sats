staload "foundation/pixel.sats"
staload "mem.sats"
staload "gfx/draw_types.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"

(* Every call returns the pixel width of the text, a screen coordinate (PxNat: a line wider than that is refused
   when it is shaped). A request that cannot be served (invalid
   source, no native session, layout failure) leaves a report on f (font_report) and returns 0; the draw functions never
   return a negative or ~1 value. *)
fun font_draw(f: !Font, r: !Rend, x: DrawPlace, y: DrawPlace, p: ptr, n: Nat, c: uint):<1> PxNat
fun font_draw_buf(
    f: !Font,
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    b: !Buf,
    n: Nat,
    c: uint
):<1> PxNat
(* The n bytes of b at i. A slice that is not inside b is refused (reported, 0); n is the plain length
   the caller asks for, parsed there: a negative one is such a slice. *)
fun font_draw_at{n:int}(
    f: !Font,
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    b: !Buf,
    i: Nat,
    n: int(n),
    c: uint
):<1> PxNat
fun font_draw_scaled_buf(
    f: !Font,
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    b: !Buf,
    n: Nat,
    c: uint,
    snum: [k:pos] int(k),
    sden: [k:pos] int(k)
):<1> PxNat
fun font_width(f: !Font, r: !Rend, p: ptr, n: Nat):<1> PxNat
fun font_width_buf(f: !Font, r: !Rend, b: !Buf, n: Nat):<1> PxNat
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

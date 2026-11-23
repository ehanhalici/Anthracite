staload "mem.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
fun font_draw(f: !Font, r: !Rend, x: int, y: int, p: ptr, n: int, c: uint): int
fun font_draw_buf(f: !Font, r: !Rend, x: int, y: int, b: !Buf, n: int, c: uint): int
fun font_draw_at(f: !Font, r: !Rend, x: int, y: int, b: !Buf, i: int, n: int, c: uint): int
fun font_draw_scaled(f: !Font, r: !Rend, x: int, y: int, p: ptr, n: int, c: uint, snum: int, sden: int): int
fun font_draw_scaled_buf(f: !Font, r: !Rend, x: int, y: int, b: !Buf, n: int, c: uint, snum: int, sden: int): int
fun font_width(f: !Font, r: !Rend, p: ptr, n: int): int
fun font_width_buf(f: !Font, r: !Rend, b: !Buf, n: int): int

(* The renderer: the one drawing face of the program. Its state is that of the drawing backend the
   program is built with (cmake/Backend.cmake), so no call asks which one draws; no graphics library
   shows here. Only the backend's own directory looks inside a Rend (tools/lint/ats_modules.py).

   gfx_gpu + gfx_gl  OpenGL: quads gathered into batches (gfx_gpu, which any graphics card interface
                     can use), drawn through the device calls of gfx_gl
   gfx_gpu + gfx_dx  Direct3D 11, in the same way
   gfx_cpu           the processor alone: a frame of pixels in memory *)
staload "mem.sats"
staload "foundation/instant.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "foundation/doc_pixel.sats"
staload "gfx/draw_types.sats"
#if defined(ANTHRACITE_GFX_CPU)
#then
staload STATE = "gfx_cpu/gfx_state.sats"
#else
staload STATE = "gfx_gpu/gfx_state.sats"

#endif

vtypedef Rend = $STATE.RendState

(* A texture of the renderer, or none. It is a name: what it names is freed by rend_tex_free or, at
   the latest, with the renderer. *)
typedef Tex = $STATE.TexState

fun tex_none():<> Tex
fun tex_is_none(t: Tex):<> bool

(* Opened over a window: gfx/present.sats. *)
fun rend_close(r: Rend):<1> void
(* What the frames from now on are shown on (win/win.sats plat_fit). Without it a pixel of the frame is one of the screen,
   as it always is when the processor draws, or Direct3D. *)
fun rend_fit(r: !Rend, fit: ScreenFit):<1> void
fun rend_begin(r: !Rend, w: PxPos, h: PxPos):<1> void
(* The width of the frame begun last; 1 before the first. *)
fun rend_width(r: !Rend):<1> PxPos
fun rend_flush(r: !Rend):<1> void
fun rend_rect(r: !Rend, x: DrawPlace, y: RectTop, w: WindowY, h: WindowY, c: uint):<1> void
(* A stroke from the square of thick pixels at (x, y) over dots of them, each one to the right and one down or up of the one
   before: those squares, or one smooth stroke where the screen is finer than the program. *)
fun rend_slant(
    r: !Rend,
    x: SlantPlace,
    y: SlantPlace,
    way: Slant,
    dots: PxNat,
    thick: WindowH,
    c: uint
):<1> void
fun rend_rect_grad(
    r: !Rend,
    x: DrawPlace,
    y: RectTop,
    w: WindowY,
    h: WindowY,
    c_top: uint,
    c_bot: uint
):<1> void
fun rend_rrect(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    rad: WindowH,
    c: uint
):<1> void
fun rend_rrect_ex(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    rtl: WindowH,
    rtr: WindowH,
    rbr: WindowH,
    rbl: WindowH,
    c_top: uint,
    c_bot: uint,
    bth: WindowH,
    bcol: uint,
    softness: WindowH
):<1> void
fun rend_quad(
    r: !Rend,
    tex: Tex,
    mode: Shade,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    u0: double,
    v0: double,
    u1: double,
    v1: double,
    c: uint
):<1> void
fun rend_quad_pixels(
    r: !Rend,
    tex: Tex,
    mode: Shade,
    x: double,
    y: double,
    w: double,
    h: double,
    u0: double,
    v0: double,
    u1: double,
    v1: double,
    c: uint
):<1> void

(* Nested clips only restrict the current parent, which the push gives back to its caller: the
   renderer holds the clip in force alone, and pop puts the parent back exactly. Neither draws the
   batch: a quad inside the clip joins it, one outside is dropped, and only one the clip's edge
   cuts draws the batch and moves the scissor. *)
fun rend_clip_push(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    width: WindowY,
    height: WindowY
):<1> ClipPushed
fun rend_clip_pop{x,y,w,h:nat | x <= DRAW_PLACE_MAX; y <= DRAW_PLACE_MAX; w <= PX_MAX; h <= PX_MAX}(
    pf: ClipOpen(x, y, w, h) | r: !Rend,
    parent: RenderClipBoxAt(x, y, w, h)
):<1> void
fun rend_capture(r: !Rend):<1> void
fun rend_blur_rect(
    r: !Rend,
    x: DrawPlace,
    y: DrawPlace,
    w: WindowY,
    h: WindowY,
    radius: PxPos
):<1> void
(* A new R8 texture of w x h, its texels not set. *)
fun rend_tex_r8(r: !Rend, w: PxPos, h: PxPos):<1> Tex
(* Writes the w x h rectangle at (x, y) of an R8 texture from byte off of pixels, whose rows are row
   bytes apart; the last row ends inside pixels. The batch is not drawn first: the caller writes
   only texels no queued quad samples, or flushes first. *)
fun rend_tex_sub_r8
    {n,o,w,h,row,skipped:nat |
        0 < w;
        w <= PX_MAX;
        0 < h;
        h <= PX_MAX;
        0 < row;
        row <= PX_MAX;
        o + skipped + w <= n
    }
(
    pf: MUL(h - 1, row, skipped) | r: !Rend,
    tex: Tex,
    x: PxNat,
    y: PxNat,
    w: int(w),
    h: int(h),
    pixels: !BufN(n),
    row: int(row),
    off: int(o)
):<1> void
(* A new texture of the w x h RGBA pixels, rows top to bottom. *)
fun rend_tex_rgba{n,w,h,a:nat | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; 4 * a <= n}(
    pf: MUL(h, w, a) | r: !Rend,
    w: int(w),
    h: int(h),
    pixels: !BufN(n)
):<1> Tex
(* Nothing the frame still draws samples it. None is nothing to free. *)
fun rend_tex_free(r: !Rend, tex: Tex):<1> void

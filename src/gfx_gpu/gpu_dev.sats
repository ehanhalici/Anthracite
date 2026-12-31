(* The graphics card under the batch renderer (gfx_gpu/render.dats): programs, textures and draw calls,
   and nothing of what is drawn where. The backend answers these calls: gfx_gl with OpenGL, gfx_dx with
   Direct3D 11. Only the
   batch renderer and that backend import this face (tools/lint/ats_modules.py). *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "foundation/screen_fit.sats"
staload "gfx/draw_types.sats"
#if defined(ANTHRACITE_GFX_DX)
#then
staload STATE = "gfx_dx/gpu_state.sats"
#else
staload STATE = "gfx_gl/gpu_state.sats"

#endif

vtypedef GpuDev = $STATE.GpuDevState
typedef GpuTex = $STATE.GpuTexState

fun gpu_tex_none():<> GpuTex
fun gpu_tex_same(a: GpuTex, b: GpuTex):<> bool

(* ---- The batch ----------------------------------------------------------------

   Vertices of gfx_gpu/vertex_layout.hats in the batch's bytes, three to a triangle. *)
stadef BATCH_MAX_VERTICES = 4096

macdef BATCH_MAX_VERTICES = 4096

(* The vertices waiting in the batch: fewer than a full batch, because push flushes before the
   last slot is taken. *)
typedef VertexCount = [n:nat | n < BATCH_MAX_VERTICES] int(n)

(* The backend opens a device in a way of its own (gfx_gl/gl_device.sats, gfx_dx/dx_device.sats). *)
fun gpu_close(d: GpuDev): void
(* What the frames from now on are shown on. Without it a pixel of the frame is one of the screen, as with Direct3D
   always. *)
fun gpu_fit(d: !GpuDev, fit: ScreenFit): void
(* A frame of w x h starts, all of it ground, cut by no scissor. *)
fun gpu_begin(d: !GpuDev, w: PxPos, h: PxPos, ground: uint): void
(* From now on clip cuts what is drawn in the frame of w x h. *)
fun gpu_scissor(d: !GpuDev, w: PxPos, h: PxPos, clip: RenderClipBox): void
(* A vertex whose u is below 0 is painted with its own colour alone, whatever the shade. *)
fun gpu_draw(d: !GpuDev, batch: !Buf, count: VertexCount, shade: Shade, tex: GpuTex): void

(* A rectangle of w x h with round corners and a border, its edge softened over softness pixels; the
   texture coordinates of its vertices are distances from its top left corner. *)
typedef RoundRect = @{
    w = WindowY,
    h = WindowY,
    top_left = WindowH,
    top_right = WindowH,
    bottom_right = WindowH,
    bottom_left = WindowH,
    border = WindowH,
    border_color = uint,
    softness = WindowH
}

(* The frame's size is told again: the round and the blurred draws have programs of their own. *)
fun gpu_draw_round(
    d: !GpuDev,
    w: PxPos,
    h: PxPos,
    batch: !Buf,
    count: VertexCount,
    shape: RoundRect
): void

(* ---- The captured frame -------------------------------------------------------- *)

(* What the frame of w x h shows by now goes to a texture. *)
fun gpu_capture(d: !GpuDev, w: PxPos, h: PxPos): void
(* That texture; none before the first capture. *)
fun gpu_captured(d: !GpuDev): GpuTex
(* The texture coordinate of the frame's row y in it: a card may keep its rows bottom up. *)
fun gpu_captured_v(y: double, h: PxPos): double
(* Draws the batch with the captured frame, each pixel the mean of 9 x 9 samples radius apart. *)
fun gpu_draw_blurred(
    d: !GpuDev,
    w: PxPos,
    h: PxPos,
    batch: !Buf,
    count: VertexCount,
    radius: PxPos
): void

(* ---- Textures: as rend_tex_* (gfx/gfx.sats) ------------------------------------- *)

fun gpu_tex_r8(d: !GpuDev, w: PxPos, h: PxPos): GpuTex
fun gpu_tex_sub_r8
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
    pf: MUL(h - 1, row, skipped) | d: !GpuDev,
    tex: GpuTex,
    x: PxNat,
    y: PxNat,
    w: int(w),
    h: int(h),
    pixels: !BufN(n),
    row: int(row),
    off: int(o)
): void
fun gpu_tex_rgba{n,w,h,a:nat | 0 < w; w <= PX_MAX; 0 < h; h <= PX_MAX; 4 * a <= n}(
    pf: MUL(h, w, a) | d: !GpuDev,
    w: int(w),
    h: int(h),
    pixels: !BufN(n)
): GpuTex
fun gpu_tex_free(d: !GpuDev, tex: GpuTex): void

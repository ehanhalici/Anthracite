fun is_shade(a: Shade, b: Shade): bool = shade_code(a) = shade_code(b)

implement tex_none() = gpu_tex_none()

implement tex_is_none(t) = gpu_tex_same(t, gpu_tex_none())

implement render_over(dev) =
    REND(@{
        dev = dev,
        fine = false,
        batch = buf_make(BATCH_MAX_VERTICES * RENDER_VERTEX_BYTES),
        clip = viewport_box(1, 1),
        scissor = viewport_box(1, 1),
        room = quad_room(viewport_box(1, 1)),
        reach = reach_none(),
        hold = BatchLoose(),
        nvert = 0,
        mode = ShadeNone(),
        tex = gpu_tex_none(),
        vw = 1,
        vh = 1
    })

implement render_device_change(r, change, env) = let
    val+ @REND(s) = r
    val () = s.dev := change(s.dev, env)
in
    fold@(r)
end

implement rend_close(r) = let
    val+ ~REND(s) = r
    val () = gpu_close(s.dev)
in
    buf_free(s.batch)
end

(* No quad waits any more. *)
fn batch_empty(r: !Rend): void =
    case+ r of
    | @REND(s) => let
            val () = s.nvert := 0
            val () = s.reach := reach_none()
            val () = s.hold := BatchLoose()
        in
            fold@(r)
        end

implement rend_flush(r) = let
    val+ @REND(s) = r
    val n = s.nvert
in
    if n > 0 then let
        val t0 = performance_mark()
        val () = performance_note(PERF_GL_FLUSH_CALLS, 1)
        val () = gpu_draw(s.dev, s.batch, n, s.mode, s.tex)
        val () = performance_mark_end(PERF_PHASE_REND_FLUSH, t0)
        val () = fold@(r)
    in
        batch_empty(r)
    end else
        fold@(r)
end

(* A solid vertex carries this u; the shader then fills it with its own colour whatever
   the batch samples. *)
macdef SOLID_VERTEX_U = ~1

fun batch_take(r: !Rend, mode: Shade, tex: Tex): void =
    case+ r of
    | @REND(s) => let
            val () = s.mode := mode
            val () = s.tex := tex
        in
            fold@(r)
        end

(* The batch's mode and texture are those its textured quads sample. A solid quad needs
   neither, so it joins a text batch instead of ending it (an underline under one letter
   would otherwise cost two draw calls), and a textured quad takes over a batch of solid
   quads. It does not join an image batch, whose texture may be freed before the end of
   the frame. *)
fun bind_mode(r: !Rend, mode: Shade, tex: Tex): void =
    case+ r of
    | @REND(s) => let
            val same = is_shade(s.mode, mode) andalso gpu_tex_same(s.tex, tex)
            val joins = is_shade(mode, ShadeSolid) andalso is_shade(s.mode, ShadeAlpha)
            val free = is_shade(s.mode, ShadeNone) orelse is_shade(s.mode, ShadeSolid)
        in
            fold@(r);
            if same orelse joins then
                ()
            else if free then
                batch_take(r, mode, tex)
            else let
                val () = performance_note(PERF_GL_MODE_SWITCHES, 1)
                val () = rend_flush(r)
            in
                batch_take(r, mode, tex)
            end
        end

(* Vertex number v occupies words 8v .. 8v+7: the batch grew to 32 * (v + 1)
   bytes (bufn_reserve), so every word is proven inside the capacity. *)
fun put_vertex{c,v:nat | v < BATCH_MAX_VERTICES; 32 * (v + 1) <= c}(
    b: !BufN(c),
    vi: int(v),
    x: float,
    y: float,
    cr: float,
    cg: float,
    cb: float,
    ca: float,
    u: float,
    w: float
): void = let
    val () = bufn_set_f32(b, 8 * vi + 0, x)
    val () = bufn_set_f32(b, 8 * vi + 1, y)
    val () = bufn_set_f32(b, 8 * vi + 2, cr)
    val () = bufn_set_f32(b, 8 * vi + 3, cg)
    val () = bufn_set_f32(b, 8 * vi + 4, cb)
    val () = bufn_set_f32(b, 8 * vi + 5, ca)
    val () = bufn_set_f32(b, 8 * vi + 6, u)
    val () = bufn_set_f32(b, 8 * vi + 7, w)
in
end

fun put_vertex_open(
    b: &Buf >> _,
    vi: VertexCount,
    x: float,
    y: float,
    cr: float,
    cg: float,
    cb: float,
    ca: float,
    u: float,
    v: float
): void = let
    val () = buf_index_var(b)
    val () = bufn_reserve(b, 32 * (vi + 1))
    val () = put_vertex(b, vi, x, y, cr, cg, cb, ca, u, v)
in
    buf_unindex_var(b)
end

(* Where the next vertex goes: a full batch is flushed first (nvert is 0 afterwards), then the
   vertex is written at the current count: no retry, so no recursion. *)
fun push_slot(r: !Rend): [v:nat | v < BATCH_MAX_VERTICES - 1] int(v) =
    case+ r of
    | @REND(s) => let
            val n = s.nvert
            val () = fold@(r)
        in
            if n >= BATCH_MAX_VERTICES - 1 then let
                val () = rend_flush(r)
            in
                0
            end else
                n
        end

fun push(
    r: !Rend,
    x: float,
    y: float,
    cr: float,
    cg: float,
    cb: float,
    ca: float,
    u: float,
    v: float
): void = let
    val slot = push_slot(r)
in
    case+ r of
    | @REND(s) => let
            val () = put_vertex_open(s.batch, slot, x, y, cr, cg, cb, ca, u, v)
            val () = s.nvert := slot + 1
        in
            fold@(r)
        end
end

implement rend_fit(r, fit) = let
    val+ @REND(s) = r
    val () = gpu_fit(s.dev, fit)
    val () = s.fine := fit.density > DENSITY_ONE
in
    fold@(r)
end

implement rend_begin(r, w, h) = let
    val () = batch_empty(r)
    val+ @REND(s) = r
    val whole = viewport_box(w, h)
    val () = s.vw := w
    val () = s.vh := h
    val () = s.clip := whole
    val () = s.scissor := whole
    val () = s.room := quad_room(whole)
    val () = s.mode := ShadeNone()
    val () = gpu_begin(s.dev, w, h, col_bg())
in
    fold@(r)
end

implement rend_width(r) = let
    val+ @REND(s) = r
    val w = s.vw
    prval () = fold@(r)
in
    w
end

(* Two triangles over the rectangle: the colour runs from the top pair to the bottom pair, the
   texture coordinates from (uu0, vv0) at the top left to (uu1, vv1) at the bottom right. *)
fun push_quad(
    r: !Rend,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    rt: float,
    gt: float,
    bt: float,
    at: float,
    rb: float,
    gb: float,
    bb: float,
    ab: float,
    uu0: float,
    vv0: float,
    uu1: float,
    vv1: float
): void = let
    val () = push(r, x0, y0, rt, gt, bt, at, uu0, vv0)
    val () = push(r, x1, y0, rt, gt, bt, at, uu1, vv0)
    val () = push(r, x1, y1, rb, gb, bb, ab, uu1, vv1)
    val () = push(r, x0, y0, rt, gt, bt, at, uu0, vv0)
    val () = push(r, x1, y1, rb, gb, bb, ab, uu1, vv1)
    val () = push(r, x0, y1, rb, gb, bb, ab, uu0, vv1)
in
end

fun solid_quad(
    r: !Rend,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    c_top: uint,
    c_bot: uint
): void = let
    val () = bind_mode(r, ShadeSolid, gpu_tex_none())
    val u = i2f(SOLID_VERTEX_U)
    val z = i2f(0)
in
    push_quad(
        r,
        x0,
        y0,
        x1,
        y1,
        color_red(c_top),
        color_green(c_top),
        color_blue(c_top),
        color_alpha(c_top),
        color_red(c_bot),
        color_green(c_bot),
        color_blue(c_bot),
        color_alpha(c_bot),
        u,
        z,
        u,
        z
    )
end

implement rend_rect_grad(r, x, y, w, h, c_top, c_bot) = let
    val () = performance_note(PERF_GL_QUADS, 1)
    val whole = @{left = i2f(x), top = i2f(y), right = f_sum(x, w), bottom = f_sum(y, h)}: QuadRoom
    val q = (
        if c_top = c_bot then
            quad_trim(r, whole)
        else
            whole
    ): QuadRoom
    val show = quad_admit(r, q.left, q.top, q.right, q.bottom)
in
    if quad_hidden(show) then
        ()
    else let
        val () = solid_quad(r, q.left, q.top, q.right, q.bottom, c_top, c_bot)
    in
        quad_queued(r, show)
    end
end

implement rend_rect(r, x, y, w, h, c) = rend_rect_grad(r, x, y, w, h, c, c)

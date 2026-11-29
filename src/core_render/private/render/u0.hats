fun u0(): uint = u_zero()

fun gl_batch_bind(vao: uint, vbo: uint, nbytes: int): void = let
    val () = glBindVertexArray(vao)
    val () = glBindBuffer(GL_ARRAY_BUFFER, vbo)
    val () = glBufferData(GL_ARRAY_BUFFER, anth_i2lint(nbytes), the_null_ptr, GL_DYNAMIC_DRAW)
    val () = glEnableVertexAttribArray(u_of(RENDER_POSITION_ATTRIBUTE))
    val () = glEnableVertexAttribArray(u_of(RENDER_COLOR_ATTRIBUTE))
    val () = glEnableVertexAttribArray(u_of(RENDER_TEXTURE_ATTRIBUTE))
    val () = gl_attrib(
        u_of(RENDER_POSITION_ATTRIBUTE),
        RENDER_POSITION_COMPONENTS,
        RENDER_VERTEX_BYTES,
        RENDER_POSITION_OFFSET_BYTES
    )
    val () = gl_attrib(
        u_of(RENDER_COLOR_ATTRIBUTE),
        RENDER_COLOR_COMPONENTS,
        RENDER_VERTEX_BYTES,
        RENDER_COLOR_OFFSET_BYTES
    )
    val () = gl_attrib(
        u_of(RENDER_TEXTURE_ATTRIBUTE),
        RENDER_TEXTURE_COMPONENTS,
        RENDER_VERTEX_BYTES,
        RENDER_TEXTURE_OFFSET_BYTES
    )
in
end

fun gl_init_state(prog: uint): void = let
    val () = glEnable(GL_BLEND)
    val () = glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
    val () = glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
    val () = glUseProgram(prog)
    val () = glUniform1i(gl_uloc(prog, "u_tex"), 0)
in
end

fun no_clock(): Instant = 0L

implement rend_set_clock(r, clock) = let
    val+ @REND(s) = r
in
    (s.clock := clock; fold@(r))
end

implement rend_clock(r) = let
    val+ @REND(s) = r
    val c = s.clock
in
    (fold@(r); c)
end

fun make_rend(
    prog: uint,
    blur_prog: uint,
    rect_prog: uint,
    vao: uint,
    vbo: uint,
    nbytes: int
): Rend =
    REND(@{
        prog = prog,
        blur_prog = blur_prog,
        rect_prog = rect_prog,
        blur_tex = u0(),
        vao = vao,
        vbo = vbo,
        loc_view = gl_uloc(prog, "u_view"),
        loc_mode = gl_uloc(prog, "u_mode"),
        loc_tex = gl_uloc(prog, "u_tex"),
        blur_loc_view = gl_uloc(blur_prog, "u_view"),
        blur_loc_tex = gl_uloc(blur_prog, "u_tex"),
        blur_loc_pixel = gl_uloc(blur_prog, "u_pixel"),
        rect_loc_view = gl_uloc(rect_prog, "u_view"),
        rect_loc_size = gl_uloc(rect_prog, "u_size"),
        rect_loc_radii = gl_uloc(rect_prog, "u_radii"),
        rect_loc_border = gl_uloc(rect_prog, "u_border_col"),
        rect_loc_params = gl_uloc(rect_prog, "u_params"),
        batch = buf_make(nbytes),
        clips = buf_make(RENDER_CLIP_INITIAL_BYTES),
        nvert = 0,
        mode = ShadeNone,
        tex = u0(),
        vw = 1,
        vh = 1,
        blur_w = 0,
        blur_h = 0,
        clock = no_clock
    })

implement rend_open() = let
    val prog = gl_program()
    val blur_prog = gl_blur_program()
    val rect_prog = gl_rect_program()
    var vao: uint = u0()
    var vbo: uint = u0()
    val () = glGenVertexArrays(1, vao)
    val () = glGenBuffers(1, vbo)
    val nbytes = RENDER_BATCH_MAX_VERTICES * RENDER_VERTEX_BYTES
    val () = gl_batch_bind(vao, vbo, nbytes)
    val () = gl_init_state(prog)
in
    make_rend(prog, blur_prog, rect_prog, vao, vbo, nbytes)
end

implement rend_close(r) = let
    val+ ~REND(s) = r
    val () = buf_free(s.clips)
    val () = glDeleteProgram(s.prog)
    val () = glDeleteProgram(s.blur_prog)
    val () = glDeleteProgram(s.rect_prog)
    var blur_tex: uint = s.blur_tex
    val () =
        if blur_tex <> u0() then
            glDeleteTextures(1, blur_tex)
        else
            ()
    var vao: uint = s.vao
    var vbo: uint = s.vbo
    val () = glDeleteVertexArrays(1, vao)
    val () = glDeleteBuffers(1, vbo)
in
    buf_free(s.batch)
end

fun shade_code(m: Shade): int =
    case+ m of
    | ShadeNone() => ~1
    | ShadeSolid() => 0
    | ShadeAlpha() => 1
    | ShadeRgba() => 2

fun is_shade(a: Shade, b: Shade): bool = shade_code(a) = shade_code(b)

fun gl_airlock_upload_batch(vao: uint, vbo: uint, batch: !Buf, nvert: int): void = let
    val () = glBindVertexArray(vao)
    val () = glBindBuffer(GL_ARRAY_BUFFER, vbo)
in
    glBufferSubData(
        GL_ARRAY_BUFFER,
        anth_i2lint(0),
        anth_i2lint(nvert * RENDER_VERTEX_BYTES),
        buf_ptr(batch)
    )
end

implement rend_flush(r) =
    case+ r of
    | @REND(s) => let
            val n = s.nvert
            val () =
                if n > 0 then let
                    val t0 = performance_mark(s.clock)
                    val () = performance_note(PERF_GL_FLUSH_CALLS, 1)
                    val () = gl_airlock_upload_batch(s.vao, s.vbo, s.batch, n)
                    val () = glUniform1i(s.loc_mode, shade_code(s.mode))
                    val () = glActiveTexture(GL_TEXTURE0)
                    val () = glBindTexture(GL_TEXTURE_2D, s.tex)
                    val () = glDrawArrays(GL_TRIANGLES, 0, n)
                    val () = performance_mark_end(s.clock, PERF_PHASE_REND_FLUSH, t0)
                in
                    s.nvert := 0
                end else
                    ()
        in
            fold@(r)
        end

(* A solid vertex carries this u; the shader then fills it with its own colour whatever
   the batch samples. *)
macdef SOLID_VERTEX_U = ~1

fun batch_take(r: !Rend, mode: Shade, tex: uint): void =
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
fun bind_mode(r: !Rend, mode: Shade, tex: uint): void =
    case+ r of
    | @REND(s) => let
            val same = is_shade(s.mode, mode) andalso s.tex = tex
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
fun put_vertex{c,v:nat | 32 * (v + 1) <= c}(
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

(* nvert only starts at 0 and grows by one, so a negative count is a broken
   renderer invariant: the vertex is dropped with a visible reject line. *)
fun put_vertex_open(
    b: &Buf >> _,
    n: int,
    x: float,
    y: float,
    cr: float,
    cg: float,
    cb: float,
    ca: float,
    u: float,
    v: float
): void = let
    val vi = airlock_int(n)
in
    if vi >= 0 then let
        val () = buf_index_var(b)
        val () = bufn_reserve(b, 32 * (vi + 1))
        val () = put_vertex(b, vi, x, y, cr, cg, cb, ca, u, v)
    in
        buf_unindex_var(b)
    end else
        println!("event=render_push status=rejected reason=negative_vertex_count")
end

(* A full batch is flushed first (nvert is 0 afterwards), then the vertex is
   written at the current count: no retry, so no recursion. *)
fun push_full(r: !Rend): void =
    case+ r of
    | @REND(s) => let
            val full = s.nvert >= RENDER_BATCH_MAX_VERTICES - 1
            val () = fold@(r)
        in
            if full then rend_flush(r) else ()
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
    val () = push_full(r)
in
    case+ r of
    | @REND(s) => let
            val n = s.nvert
            val () = put_vertex_open(s.batch, n, x, y, cr, cg, cb, ca, u, v)
            val () = s.nvert := n + 1
        in
            fold@(r)
        end
end

fun i2f(i: int): float = anth_d2f(n_i2d(i))

implement rend_begin(r, w, h) =
    case+ r of
    | @REND(s) => let
            val () = s.vw := (if w > 0 then w else 1)
            val () = s.vh := (if h > 0 then h else 1)
            val () = s.nvert := 0
            val () = buf_clear(s.clips)
            val () = s.mode := ShadeNone
            val () = glViewport(0, 0, s.vw, s.vh)
            val () = glDisable(GL_SCISSOR_TEST)
            val () =
                glClearColor(gl_rf(col_bg()), gl_gf(col_bg()), gl_bf(col_bg()), gl_af(col_bg()))
            val () = glClear(GL_COLOR_BUFFER_BIT)
            val () = glUseProgram(s.prog)
            val () = glUniform2f(s.loc_view, i2f(s.vw), i2f(s.vh))
            val () = glUniform1i(s.loc_tex, 0)
        in
            fold@(r)
        end

implement rend_rect_grad(r, x, y, w, h, c_top, c_bot) = let
    val () = performance_note(PERF_GL_QUADS, 1)
    val () = bind_mode(r, ShadeSolid, u0())
    val x0 = i2f(x);
    val y0 = i2f(y);
    val x1 = i2f(x + w);
    val y1 = i2f(y + h)
    val rt = gl_rf(c_top);
    val gt = gl_gf(c_top);
    val bt = gl_bf(c_top);
    val at = gl_af(c_top)
    val rb = gl_rf(c_bot);
    val gb = gl_gf(c_bot);
    val bb = gl_bf(c_bot);
    val ab = gl_af(c_bot)
    val u = i2f(SOLID_VERTEX_U)
    val z = i2f(0)
    val () = push(r, x0, y0, rt, gt, bt, at, u, z)
    val () = push(r, x1, y0, rt, gt, bt, at, u, z)
    val () = push(r, x1, y1, rb, gb, bb, ab, u, z)
    val () = push(r, x0, y0, rt, gt, bt, at, u, z)
    val () = push(r, x1, y1, rb, gb, bb, ab, u, z)
    val () = push(r, x0, y1, rb, gb, bb, ab, u, z)
in
end

implement rend_rect(r, x, y, w, h, c) = rend_rect_grad(r, x, y, w, h, c, c)

fun push_quad(
    r: !Rend,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    cr: float,
    cg: float,
    cb: float,
    ca: float,
    uu0: float,
    vv0: float,
    uu1: float,
    vv1: float
): void = let
    val () = push(r, x0, y0, cr, cg, cb, ca, uu0, vv0)
    val () = push(r, x1, y0, cr, cg, cb, ca, uu1, vv0)
    val () = push(r, x1, y1, cr, cg, cb, ca, uu1, vv1)
    val () = push(r, x0, y0, cr, cg, cb, ca, uu0, vv0)
    val () = push(r, x1, y1, cr, cg, cb, ca, uu1, vv1)
    val () = push(r, x0, y1, cr, cg, cb, ca, uu0, vv1)
in
end

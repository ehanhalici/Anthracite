fun u0(): uint = u_zero()

fun gl_batch_bind(vao: uint, vbo: uint, nbytes: Sz): void = let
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

fun make_rend(
    prog: uint,
    blur_prog: uint,
    rect_prog: uint,
    vao: uint,
    vbo: uint,
    nbytes: Sz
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
        clip = viewport_box(1, 1),
        scissor = viewport_box(1, 1),
        room = quad_room(viewport_box(1, 1)),
        reach = reach_none(),
        hold = BatchLoose(),
        nvert = 0,
        mode = ShadeNone,
        tex = u0(),
        vw = 1,
        vh = 1,
        blur_w = 0,
        blur_h = 0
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

fun shade_code(m: Shade): [r:int | ~1 <= r; r <= 2] int(r) =
    case+ m of
    | ShadeNone() => ~1
    | ShadeSolid() => 0
    | ShadeAlpha() => 1
    | ShadeRgba() => 2

fun is_shade(a: Shade, b: Shade): bool = shade_code(a) = shade_code(b)

fun gl_airlock_upload_batch(vao: uint, vbo: uint, batch: !Buf, nvert: VertexCount): void = let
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
                    val t0 = performance_mark()
                    val () = performance_note(PERF_GL_FLUSH_CALLS, 1)
                    val () = gl_airlock_upload_batch(s.vao, s.vbo, s.batch, n)
                    val () = glUniform1i(s.loc_mode, shade_code(s.mode))
                    val () = glActiveTexture(GL_TEXTURE0)
                    val () = glBindTexture(GL_TEXTURE_2D, s.tex)
                    val () = glDrawArrays(GL_TRIANGLES, 0, n)
                    val () = performance_mark_end(PERF_PHASE_REND_FLUSH, t0)
                    val () = s.reach := reach_none()
                    val () = s.hold := BatchLoose()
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
fun put_vertex{c,v:nat | v < RENDER_BATCH_MAX_VERTICES; 32 * (v + 1) <= c}(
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
fun push_slot(r: !Rend): [v:nat | v < RENDER_BATCH_MAX_VERTICES - 1] int(v) =
    case+ r of
    | @REND(s) => let
            val n = s.nvert
            val () = fold@(r)
        in
            if n >= RENDER_BATCH_MAX_VERTICES - 1 then let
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

implement rend_begin(r, w, h) =
    case+ r of
    | @REND(s) => let
            val () = s.vw := w
            val () = s.vh := h
            val () = s.nvert := 0
            val whole = viewport_box(w, h)
            val () = s.clip := whole
            val () = s.scissor := whole
            val () = s.room := quad_room(whole)
            val () = s.reach := reach_none()
            val () = s.hold := BatchLoose()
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
    val () = bind_mode(r, ShadeSolid, u0())
    val u = i2f(SOLID_VERTEX_U)
    val z = i2f(0)
in
    push_quad(
        r,
        x0,
        y0,
        x1,
        y1,
        gl_rf(c_top),
        gl_gf(c_top),
        gl_bf(c_top),
        gl_af(c_top),
        gl_rf(c_bot),
        gl_gf(c_bot),
        gl_bf(c_bot),
        gl_af(c_bot),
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

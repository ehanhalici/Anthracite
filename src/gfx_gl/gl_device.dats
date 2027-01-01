(* The device of the batch renderer (gfx_gpu/gpu_dev.sats) in OpenGL 3.3 core and OpenGL ES 3.0. The order of the calls
   is part of the behaviour: the driver sees the same sequence for the same frame. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "gfx_gpu/vertex_layout.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"
staload "gfx_gl/gpu_state.sats"
staload "gfx_gl/gl.sats"
staload "gfx_gl/shader_sources.sats"
staload "gfx_gl/gl_program.sats"
staload "gfx_gl/gl_device.sats"

implement gpu_tex_none() = NO_TEXTURE

implement gpu_tex_same(a, b) = gl_texture_same(a, b)

fn f_of{n:int}(n: int(n)):<> float = anth_d2f(n_i2d(n))

(* A vertex attribute of components floats, off bytes into a vertex. *)
fn attribute{o:nat}(i: uint, components: Sz, off: int(o)):<!wrt> void =
    glVertexAttribPointer(
        i,
        components,
        GL_FLOAT,
        GL_FALSE,
        RENDER_VERTEX_BYTES,
        gl_buffer_offset(off)
    )

fn gl_batch_bind(vao: GlVertexArray, vbo: GlBuffer): void = let
    val () = glBindVertexArray(vao)
    val () = glBindBuffer(GL_ARRAY_BUFFER, vbo)
    val () = glEnableVertexAttribArray(u_of(RENDER_POSITION_ATTRIBUTE))
    val () = glEnableVertexAttribArray(u_of(RENDER_COLOR_ATTRIBUTE))
    val () = glEnableVertexAttribArray(u_of(RENDER_TEXTURE_ATTRIBUTE))
    val () = attribute(
        u_of(RENDER_POSITION_ATTRIBUTE),
        RENDER_POSITION_COMPONENTS,
        RENDER_POSITION_OFFSET_BYTES
    )
    val () =
        attribute(u_of(RENDER_COLOR_ATTRIBUTE), RENDER_COLOR_COMPONENTS, RENDER_COLOR_OFFSET_BYTES)
    val () = attribute(
        u_of(RENDER_TEXTURE_ATTRIBUTE),
        RENDER_TEXTURE_COMPONENTS,
        RENDER_TEXTURE_OFFSET_BYTES
    )
in
end

fn gl_init_state(prog: GlProgram): void = let
    val () = glEnable(GL_BLEND)
    val () = glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
    val () = glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
    val () = glUseProgram(prog)
    val () = glUniform1i(glGetUniformLocation(prog, "u_tex"), 0)
in
end

(* The device over its three programs. *)
fn device_over(prog: GlProgram, blur_prog: GlProgram, rect_prog: GlProgram): GpuDev = let
    var vao: GlVertexArray = NO_VERTEX_ARRAY
    var vbo: GlBuffer = NO_BUFFER
    val () = glGenVertexArrays(1, vao)
    val () = glGenBuffers(1, vbo)
    val () = gl_batch_bind(vao, vbo)
    val () = gl_init_state(prog)
in
    GPU_GL(@{
        prog = prog,
        blur_prog = blur_prog,
        rect_prog = rect_prog,
        blur_tex = NO_TEXTURE,
        vao = vao,
        vbo = vbo,
        loc_view = glGetUniformLocation(prog, "u_view"),
        loc_mode = glGetUniformLocation(prog, "u_mode"),
        loc_tex = glGetUniformLocation(prog, "u_tex"),
        blur_loc_view = glGetUniformLocation(blur_prog, "u_view"),
        blur_loc_tex = glGetUniformLocation(blur_prog, "u_tex"),
        blur_loc_pixel = glGetUniformLocation(blur_prog, "u_pixel"),
        rect_loc_view = glGetUniformLocation(rect_prog, "u_view"),
        rect_loc_size = glGetUniformLocation(rect_prog, "u_size"),
        rect_loc_radii = glGetUniformLocation(rect_prog, "u_radii"),
        rect_loc_border = glGetUniformLocation(rect_prog, "u_border_col"),
        rect_loc_params = glGetUniformLocation(rect_prog, "u_params"),
        density = DENSITY_ONE,
        screen_w = 1,
        screen_h = 1,
        blur_w = 0,
        blur_h = 0
    })
end

(* All three programs, or none is kept. *)
fn device_of(quad: ProgramBuilt, blur: ProgramBuilt, round: ProgramBuilt): GlOpening =
    case+ quad of
    | ~ProgramRefused() => let
            val () = program_drop(blur)
            val () = program_drop(round)
        in
            GlRefused()
        end
    | ~ProgramReady(quad) => (
            case+ blur of
            | ~ProgramRefused() => let
                    val () = glDeleteProgram(quad)
                    val () = program_drop(round)
                in
                    GlRefused()
                end
            | ~ProgramReady(blur) => (
                    case+ round of
                    | ~ProgramRefused() => let
                            val () = glDeleteProgram(quad)
                            val () = glDeleteProgram(blur)
                        in
                            GlRefused()
                        end
                    | ~ProgramReady(round) => GlReady(device_over(quad, blur, round))
                )
        )

(* Each program is built whatever became of the others, so the log names every one that failed. *)
implement gl_device_open() = let
    val quad = program_build(VERTEX_SOURCE, QUAD_SOURCE)
    val blur = program_build(VERTEX_SOURCE, BLUR_SOURCE)
    val round = program_build(VERTEX_SOURCE, ROUND_SOURCE)
in
    device_of(quad, blur, round)
end

implement gl_device_anew(gone) =
    case+ gl_device_open() of
    | ~GlRefused() => gone
    | ~GlReady(dev) => let
            (* its names are of the context that is gone: here they would delete those of another *)
            val+ ~GPU_GL(_) = gone
        in
            dev
        end

(* None is no texture to delete. *)
fn texture_delete(tex: GpuTex):<!wrt> void = let
    var t: GpuTex = tex
in
    if gl_texture_same(tex, NO_TEXTURE) then
        ()
    else
        glDeleteTextures(1, t)
end

implement gpu_close(d) = let
    val+ ~GPU_GL(s) = d
    val () = glDeleteProgram(s.prog)
    val () = glDeleteProgram(s.blur_prog)
    val () = glDeleteProgram(s.rect_prog)
    val () = texture_delete(s.blur_tex)
    var vao: GlVertexArray = s.vao
    var vbo: GlBuffer = s.vbo
    val () = glDeleteVertexArrays(1, vao)
in
    glDeleteBuffers(1, vbo)
end

implement gpu_fit(d, fit) = let
    val+ @GPU_GL(s) = d
    val () = s.density := fit.density
    val () = s.screen_w := fit.w
    val () = s.screen_h := fit.h
in
    fold@(d)
end

(* The screen under a frame of w x h. *)
fn screen_under(d: !GpuDev, w: PxPos, h: PxPos): ScreenFit = let
    val+ GPU_GL(s) = d
in
    if s.density = DENSITY_ONE then
        screen_as_is(w, h)
    else
        @{density = s.density, w = s.screen_w, h = s.screen_h}
end

(* A side of the screen in pixels of the frame, a part of one included. *)
fn view_side(side: PxPos, density: Density): float =
    g0float2float_double_float(n_i2d(side) / density_ratio(density))

(* A program is told the size of what it draws on, which is in proportion to the viewport. *)
fn view_told(d: !GpuDev, at: UniformLoc, w: PxPos, h: PxPos): void = let
    val screen = screen_under(d, w, h)
in
    glUniform2f(at, view_side(screen.w, screen.density), view_side(screen.h, screen.density))
end

(* The program of plain and textured quads, told the size of the frame. *)
fn base_program(d: !GpuDev, w: PxPos, h: PxPos): void = let
    val+ GPU_GL(s) = d
    val () = glUseProgram(s.prog)
    val () = view_told(d, s.loc_view, w, h)
in
    glUniform1i(s.loc_tex, 0)
end

implement gpu_begin(d, w, h, ground) = let
    val screen = screen_under(d, w, h)
    val () = glViewport(0, 0, screen.w, screen.h)
    val () = glDisable(GL_SCISSOR_TEST)
    val () = glClearColor(
        color_red(ground),
        color_green(ground),
        color_blue(ground),
        color_alpha(ground)
    )
    val () = glClear(GL_COLOR_BUFFER_BIT)
in
    base_program(d, w, h)
end

(* The scissor's origin is the bottom left of the surface: height pixels up from the top, less the
   clip's top and extent. *)
fn clip_apply(screen: ScreenFit, clip: RenderClipBox): void = let
    val left = edge_before(clip.x, screen.density)
    val top = edge_before(clip.y, screen.density)
    val right = edge_after(clip.x + clip.width, screen.density)
    val bottom = edge_after(clip.y + clip.height, screen.density)
    val () = glEnable(GL_SCISSOR_TEST)
in
    glScissor(left, screen.h - bottom, max(0, right - left), max(0, bottom - top))
end

(* The whole viewport needs no scissor. *)
implement gpu_scissor(d, w, h, clip) =
    if clip_is(clip, viewport_box(w, h)) then
        glDisable(GL_SCISSOR_TEST)
    else
        clip_apply(screen_under(d, w, h), clip)

(* Memory of its own for every batch. The card still reads what the batch before it left in the buffer: written over in
   place, a phone's driver (Mali) copies the whole buffer for each batch, which took more time than all the rest of a
   frame. *)
fn upload_batch(d: !GpuDev, batch: !Buf, count: VertexCount): void = let
    val+ GPU_GL(s) = d
    val () = glBindVertexArray(s.vao)
    val () = glBindBuffer(GL_ARRAY_BUFFER, s.vbo)
in
    glBufferData(
        GL_ARRAY_BUFFER,
        anth_i2lint(count * RENDER_VERTEX_BYTES),
        buf_ptr(batch),
        GL_STREAM_DRAW
    )
end

implement gpu_draw(d, batch, count, shade, tex) = let
    val () = upload_batch(d, batch, count)
    val+ GPU_GL(s) = d
    val () = glUniform1i(s.loc_mode, shade_code(shade))
    val () = glActiveTexture(GL_TEXTURE0)
    val () = glBindTexture(GL_TEXTURE_2D, tex)
in
    glDrawArrays(GL_TRIANGLES, 0, count)
end

fn round_uniforms(d: !GpuDev, w: PxPos, h: PxPos, shape: RoundRect): void = let
    val+ GPU_GL(s) = d
    val line = shape.border_color
    val () = glUseProgram(s.rect_prog)
    val () = view_told(d, s.rect_loc_view, w, h)
    val () = glUniform2f(s.rect_loc_size, f_of(shape.w), f_of(shape.h))
    val () = glUniform4f(
        s.rect_loc_radii,
        f_of(shape.top_left),
        f_of(shape.top_right),
        f_of(shape.bottom_right),
        f_of(shape.bottom_left)
    )
    val () = glUniform4f(
        s.rect_loc_border,
        color_red(line),
        color_green(line),
        color_blue(line),
        color_alpha(line)
    )
in
    glUniform4f(
        s.rect_loc_params,
        f_of(shape.border),
        f_of(shape.softness),
        view_side(1, s.density),
        f_of(0)
    )
end

implement gpu_draw_round(d, w, h, batch, count, shape) = let
    val () = upload_batch(d, batch, count)
    val () = round_uniforms(d, w, h, shape)
    val () = glDrawArrays(GL_TRIANGLES, 0, count)
in
    base_program(d, w, h)
end

(* Sampled between texels and held at the edges. *)
fn tex_params(): void = let
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
    val () = glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
in
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
end

(* The texture of the captured frame is there and as large as the frame. *)
fn capture_prepare(d: !GpuDev, w: PxPos, h: PxPos): void = let
    val+ @GPU_GL(s) = d
    var tex: GpuTex = s.blur_tex
    val fresh = gl_texture_same(tex, NO_TEXTURE)
    val resized = s.blur_w <> w orelse s.blur_h <> h
    val () = if fresh then glGenTextures(1, tex) else ()
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () =
        if fresh orelse resized then
            glTexImage2D(
                GL_TEXTURE_2D,
                0,
                GL_RGBA8,
                w,
                h,
                0,
                GL_RGBA,
                GL_UNSIGNED_BYTE,
                the_null_ptr
            )
        else
            ()
    val () = tex_params()
    val () = s.blur_tex := tex
    val () = s.blur_w := w
    val () = s.blur_h := h
in
    fold@(d)
end

implement gpu_capture(d, w, h) = let
    val screen = screen_under(d, w, h)
    val () = capture_prepare(d, screen.w, screen.h)
    val+ GPU_GL(s) = d
    val () = glBindTexture(GL_TEXTURE_2D, s.blur_tex)
in
    glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 0, 0, screen.w, screen.h)
end

implement gpu_captured(d) = let
    val+ GPU_GL(s) = d
in
    s.blur_tex
end

(* OpenGL copies a frame bottom row first. A last row that stands out of the screen by a part is not told apart: what is
   captured is only shown blurred. *)
implement gpu_captured_v(y, h) = (n_i2d(h) - y) / n_i2d(h)

implement gpu_draw_blurred(d, w, h, batch, count, radius) = let
    val () = upload_batch(d, batch, count)
    val+ GPU_GL(s) = d
    val () = glUseProgram(s.blur_prog)
    val () = view_told(d, s.blur_loc_view, w, h)
    val () = glUniform1i(s.blur_loc_tex, 0)
    val () = glUniform2f(s.blur_loc_pixel, f_of(radius) / f_of(w), f_of(radius) / f_of(h))
    val () = glActiveTexture(GL_TEXTURE0)
    val () = glBindTexture(GL_TEXTURE_2D, s.blur_tex)
    val () = glDrawArrays(GL_TRIANGLES, 0, count)
in
    base_program(d, w, h)
end

implement gpu_tex_r8(d, w, h) = let
    var tex: GpuTex = NO_TEXTURE
    val () = glGenTextures(1, tex)
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () = glTexImage2D(GL_TEXTURE_2D, 0, GL_R8, w, h, 0, GL_RED, GL_UNSIGNED_BYTE, the_null_ptr)
    val () = tex_params()
in
    tex
end

(* The upload starts at byte off of pixels (inside it, by the call's type). The pointer is only
   handed to OpenGL, never read. *)
implement gpu_tex_sub_r8(pf | d, tex, x, y, w, h, pixels, row, off) = let
    val () = glPixelStorei(GL_UNPACK_ROW_LENGTH, row)
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () = glTexSubImage2D(
        GL_TEXTURE_2D,
        0,
        x,
        y,
        w,
        h,
        GL_RED,
        GL_UNSIGNED_BYTE,
        ptr_add<byte>(bufn_ptr(pixels), off)
    )
in
    glPixelStorei(GL_UNPACK_ROW_LENGTH, 0)
end

implement gpu_tex_rgba(pf | d, w, h, pixels) = let
    var tex: GpuTex = NO_TEXTURE
    val () = glGenTextures(1, tex)
    val () = glBindTexture(GL_TEXTURE_2D, tex)
    val () = glTexImage2D(
        GL_TEXTURE_2D,
        0,
        GL_RGBA8,
        w,
        h,
        0,
        GL_RGBA,
        GL_UNSIGNED_BYTE,
        bufn_ptr(pixels)
    )
    val () = tex_params()
in
    tex
end

implement gpu_tex_free(d, tex) = texture_delete(tex)

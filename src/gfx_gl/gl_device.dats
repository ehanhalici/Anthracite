(* The device of the batch renderer (gfx_gpu/gpu_dev.sats) in OpenGL 3.3 core. The order of the calls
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
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "gfx/draw_types.sats"
staload "gfx_gpu/gpu_dev.sats"
staload "gfx_gl/gpu_state.sats"
staload "gfx_gl/gl.sats"
staload "gfx_gl/gl_device.sats"

(* The object name of none. *)
fn no_object():<> uint = u_zero()

implement gpu_tex_none() = no_object()

implement gpu_tex_same(a, b) = a = b

fn f_of{n:int}(n: int(n)):<> float = anth_d2f(n_i2d(n))

fn gl_batch_bind(vao: uint, vbo: uint, nbytes: Sz): void = let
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

fn gl_init_state(prog: uint): void = let
    val () = glEnable(GL_BLEND)
    val () = glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
    val () = glPixelStorei(GL_UNPACK_ALIGNMENT, 1)
    val () = glUseProgram(prog)
    val () = glUniform1i(gl_uloc(prog, "u_tex"), 0)
in
end

(* Whether the program linked; what kept it from linking is logged (gl.cats). *)
fn linked(prog: uint): bool = let
    var status: int = 0
    val () = glGetProgramiv(prog, GL_LINK_STATUS, status)
in
    status <> 0
end

(* The device over its three linked programs. *)
fn device_over(prog: uint, blur_prog: uint, rect_prog: uint): GpuDev = let
    var vao: uint = no_object()
    var vbo: uint = no_object()
    val () = glGenVertexArrays(1, vao)
    val () = glGenBuffers(1, vbo)
    val () = gl_batch_bind(vao, vbo, BATCH_MAX_VERTICES * RENDER_VERTEX_BYTES)
    val () = gl_init_state(prog)
in
    GPU_GL(@{
        prog = prog,
        blur_prog = blur_prog,
        rect_prog = rect_prog,
        blur_tex = no_object(),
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
        blur_w = 0,
        blur_h = 0
    })
end

implement gl_device_open() = let
    val prog = gl_program()
    val blur_prog = gl_blur_program()
    val rect_prog = gl_rect_program()
in
    if linked(prog) andalso linked(blur_prog) andalso linked(rect_prog) then
        GlReady(device_over(prog, blur_prog, rect_prog))
    else let
        val () = glDeleteProgram(prog)
        val () = glDeleteProgram(blur_prog)
        val () = glDeleteProgram(rect_prog)
    in
        GlRefused()
    end
end

implement gpu_close(d) = let
    val+ ~GPU_GL(s) = d
    val () = glDeleteProgram(s.prog)
    val () = glDeleteProgram(s.blur_prog)
    val () = glDeleteProgram(s.rect_prog)
    var blur_tex: uint = s.blur_tex
    val () =
        if blur_tex <> no_object() then
            glDeleteTextures(1, blur_tex)
        else
            ()
    var vao: uint = s.vao
    var vbo: uint = s.vbo
    val () = glDeleteVertexArrays(1, vao)
in
    glDeleteBuffers(1, vbo)
end

(* The program of plain and textured quads, told the size of the frame. *)
fn base_program(d: !GpuDev, w: PxPos, h: PxPos): void = let
    val+ GPU_GL(s) = d
    val () = glUseProgram(s.prog)
    val () = glUniform2f(s.loc_view, f_of(w), f_of(h))
in
    glUniform1i(s.loc_tex, 0)
end

implement gpu_begin(d, w, h, ground) = let
    val () = glViewport(0, 0, w, h)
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
fn clip_apply(height: PxPos, clip: RenderClipBox): void = let
    val () = glEnable(GL_SCISSOR_TEST)
in
    glScissor(clip.x, height - clip.y - clip.height, clip.width, clip.height)
end

(* The whole viewport needs no scissor. *)
implement gpu_scissor(d, w, h, clip) =
    if clip_is(clip, viewport_box(w, h)) then
        glDisable(GL_SCISSOR_TEST)
    else
        clip_apply(h, clip)

fn upload_batch(d: !GpuDev, batch: !Buf, count: VertexCount): void = let
    val+ GPU_GL(s) = d
    val () = glBindVertexArray(s.vao)
    val () = glBindBuffer(GL_ARRAY_BUFFER, s.vbo)
in
    glBufferSubData(
        GL_ARRAY_BUFFER,
        anth_i2lint(0),
        anth_i2lint(count * RENDER_VERTEX_BYTES),
        buf_ptr(batch)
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
    val () = glUniform2f(s.rect_loc_view, f_of(w), f_of(h))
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
    glUniform4f(s.rect_loc_params, f_of(shape.border), f_of(shape.softness), f_of(0), f_of(0))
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
    var tex: uint = s.blur_tex
    val fresh = tex = no_object()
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
    val () = capture_prepare(d, w, h)
    val+ GPU_GL(s) = d
    val () = glBindTexture(GL_TEXTURE_2D, s.blur_tex)
in
    glCopyTexSubImage2D(GL_TEXTURE_2D, 0, 0, 0, 0, 0, w, h)
end

implement gpu_captured(d) = let
    val+ GPU_GL(s) = d
in
    s.blur_tex
end

(* OpenGL copies a frame bottom row first. *)
implement gpu_captured_v(y, h) = (n_i2d(h) - y) / n_i2d(h)

implement gpu_draw_blurred(d, w, h, batch, count, radius) = let
    val () = upload_batch(d, batch, count)
    val+ GPU_GL(s) = d
    val () = glUseProgram(s.blur_prog)
    val () = glUniform2f(s.blur_loc_view, f_of(w), f_of(h))
    val () = glUniform1i(s.blur_loc_tex, 0)
    val () = glUniform2f(s.blur_loc_pixel, f_of(radius) / f_of(w), f_of(radius) / f_of(h))
    val () = glActiveTexture(GL_TEXTURE0)
    val () = glBindTexture(GL_TEXTURE_2D, s.blur_tex)
    val () = glDrawArrays(GL_TRIANGLES, 0, count)
in
    base_program(d, w, h)
end

implement gpu_tex_r8(d, w, h) = let
    var tex: uint = no_object()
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
    var tex: uint = no_object()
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

implement gpu_tex_free(d, tex) = let
    var t: uint = tex
in
    if tex <> no_object() then
        glDeleteTextures(1, t)
    else
        ()
end

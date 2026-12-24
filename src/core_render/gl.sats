%{#
#include "core_render/gl.cats"
%}

macdef GL_COLOR_BUFFER_BIT = $extval(int, "GL_COLOR_BUFFER_BIT")
macdef GL_ARRAY_BUFFER = $extval(int, "GL_ARRAY_BUFFER")
macdef GL_DYNAMIC_DRAW = $extval(int, "GL_DYNAMIC_DRAW")
macdef GL_FLOAT = $extval(int, "GL_FLOAT")
macdef GL_FALSE = $extval(int, "GL_FALSE")
macdef GL_TRIANGLES = $extval(int, "GL_TRIANGLES")
macdef GL_BLEND = $extval(int, "GL_BLEND")
macdef GL_SRC_ALPHA = $extval(int, "GL_SRC_ALPHA")
macdef GL_ONE_MINUS_SRC_ALPHA = $extval(int, "GL_ONE_MINUS_SRC_ALPHA")
macdef GL_SCISSOR_TEST = $extval(int, "GL_SCISSOR_TEST")
macdef GL_TEXTURE_2D = $extval(int, "GL_TEXTURE_2D")
macdef GL_TEXTURE0 = $extval(int, "GL_TEXTURE0")
macdef GL_RED = $extval(int, "GL_RED")
macdef GL_R8 = $extval(int, "GL_R8")
macdef GL_RGBA = $extval(int, "GL_RGBA")
macdef GL_RGBA8 = $extval(int, "GL_RGBA8")
macdef GL_UNSIGNED_BYTE = $extval(int, "GL_UNSIGNED_BYTE")
macdef GL_LINEAR = $extval(int, "GL_LINEAR")
macdef GL_TEXTURE_MIN_FILTER = $extval(int, "GL_TEXTURE_MIN_FILTER")
macdef GL_TEXTURE_MAG_FILTER = $extval(int, "GL_TEXTURE_MAG_FILTER")
macdef GL_TEXTURE_WRAP_S = $extval(int, "GL_TEXTURE_WRAP_S")
macdef GL_TEXTURE_WRAP_T = $extval(int, "GL_TEXTURE_WRAP_T")
macdef GL_CLAMP_TO_EDGE = $extval(int, "GL_CLAMP_TO_EDGE")
macdef GL_UNPACK_ALIGNMENT = $extval(int, "GL_UNPACK_ALIGNMENT")
macdef GL_UNPACK_ROW_LENGTH = $extval(int, "GL_UNPACK_ROW_LENGTH")

(* Where a program keeps one uniform. gl_uloc is its only source and glUniform* its only use, so
   no other number passes for a location. The C type is int (GLint): tools/lint/c_bindings.py
   compares this spelling with the C declarations. *)
abst@ype UniformLoc = $extype "int"

fun gl_program(): uint = "mac#anth_make_program"
fun gl_blur_program(): uint = "mac#anth_make_blur_program"
fun gl_rect_program(): uint = "mac#anth_make_rect_program"
fun gl_uloc(prog: uint, name: string): UniformLoc = "mac#anth_uloc"
fun gl_rf(c: uint): float = "mac#anth_rf"
fun gl_gf(c: uint): float = "mac#anth_gf"
fun gl_bf(c: uint): float = "mac#anth_bf"
fun gl_af(c: uint): float = "mac#anth_af"

fun glViewport(x: int, y: int, w: int, h: int): void = "mac#"
fun glClearColor(r: float, g: float, b: float, a: float): void = "mac#"
fun glClear(mask: int): void = "mac#"
fun glUseProgram(p: uint): void = "mac#"
fun glUniform2f(loc: UniformLoc, x: float, y: float): void = "mac#"
fun glUniform4f(loc: UniformLoc, x: float, y: float, z: float, w: float): void = "mac#"
fun glUniform1i(loc: UniformLoc, v: int): void = "mac#"
fun glEnable(cap: int): void = "mac#"
fun glDisable(cap: int): void = "mac#"
fun glBlendFunc(s: int, d: int): void = "mac#"
fun glScissor(x: int, y: int, w: int, h: int): void = "mac#"
fun glGenVertexArrays(n: int, a: &uint >> _): void = "mac#"
fun glGenBuffers(n: int, a: &uint >> _): void = "mac#"
fun glBindVertexArray(a: uint): void = "mac#"
fun glBindBuffer(target: int, b: uint): void = "mac#"
fun glBufferData(target: int, size: lint, data: ptr, usage: int): void = "mac#"
fun glBufferSubData(target: int, off: lint, size: lint, data: ptr): void = "mac#"
fun glEnableVertexAttribArray(i: uint): void = "mac#"
fun gl_attrib(i: uint, size: int, stride: int, off: int): void = "mac#anth_attrib"
fun glDrawArrays(mode: int, first: int, count: int): void = "mac#"
fun glDeleteProgram(p: uint): void = "mac#"
fun glDeleteVertexArrays(n: int, a: &uint): void = "mac#"
fun glDeleteBuffers(n: int, a: &uint): void = "mac#"
fun glGenTextures(n: int, t: &uint >> _): void = "mac#"
fun glDeleteTextures(n: int, t: &uint): void = "mac#"
fun glBindTexture(target: int, t: uint): void = "mac#"
fun glTexParameteri(target: int, name: int, v: int): void = "mac#"
fun glTexImage2D(
    target: int,
    level: int,
    internal: int,
    w: int,
    h: int,
    border: int,
    format: int,
    ty: int,
    data: ptr
): void = "mac#"
fun glTexSubImage2D(
    target: int,
    level: int,
    x: int,
    y: int,
    w: int,
    h: int,
    format: int,
    ty: int,
    data: ptr
): void = "mac#"
fun glCopyTexSubImage2D(
    target: int,
    level: int,
    xoff: int,
    yoff: int,
    x: int,
    y: int,
    w: int,
    h: int
): void = "mac#"
fun glPixelStorei(name: int, v: int): void = "mac#"
fun glActiveTexture(t: int): void = "mac#"
fun glFinish(): void = "mac#"

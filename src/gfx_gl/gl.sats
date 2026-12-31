%{#
#ifndef ANTH_GL_SATS
#define ANTH_GL_SATS

#ifdef __ANDROID__
#include <GLES3/gl3.h>
#else
#define GL_GLEXT_PROTOTYPES 1
#include <GL/gl.h>
#endif
#include <stdint.h>

static inline void *anth_buffer_offset(int bytes) { return (void *)(intptr_t)bytes; }

#endif
%}

(* The calls the device is made of, which OpenGL 3.3 core and OpenGL ES 3.0 both have (gfx_gl/gl_program.dats, gfx_gl/gl_device.dats). *)
staload "gfx_gl/gpu_state.sats"

(* The name of a shader: it lives only until its program is linked. *)
abst@ype GlShader = $extype "GLuint"

(* No object of the kind. *)
macdef NO_TEXTURE = $extval(GpuTexState, "0")
macdef NO_VERTEX_ARRAY = $extval(GlVertexArray, "0")
macdef NO_BUFFER = $extval(GlBuffer, "0")

(* The enumerators, each of the type of the place it goes to: none passes for a size or a count, nor
   what is bound to a buffer for what is bound to a texture. *)
abst@ype GlEnum = $extype "GLenum"
abst@ype GlCapability = $extype "GLenum"
abst@ype GlBufferTarget = $extype "GLenum"
abst@ype GlTextureTarget = $extype "GLenum"
abst@ype GlShaderKind = $extype "GLenum"
abst@ype GlShaderStatus = $extype "GLenum"
abst@ype GlProgramStatus = $extype "GLenum"
abst@ype GlClearMask = $extype "GLbitfield"
abst@ype GlBoolean = $extype "GLboolean"
(* How a texture keeps its texels, and the values of its settings: OpenGL takes these as a GLint. *)
abst@ype GlTextureValue = $extype "GLint"

macdef GL_BLEND = $extval(GlCapability, "GL_BLEND")
macdef GL_SCISSOR_TEST = $extval(GlCapability, "GL_SCISSOR_TEST")
macdef GL_ARRAY_BUFFER = $extval(GlBufferTarget, "GL_ARRAY_BUFFER")
macdef GL_TEXTURE_2D = $extval(GlTextureTarget, "GL_TEXTURE_2D")
macdef GL_VERTEX_SHADER = $extval(GlShaderKind, "GL_VERTEX_SHADER")
macdef GL_FRAGMENT_SHADER = $extval(GlShaderKind, "GL_FRAGMENT_SHADER")
macdef GL_COMPILE_STATUS = $extval(GlShaderStatus, "GL_COMPILE_STATUS")
macdef GL_LINK_STATUS = $extval(GlProgramStatus, "GL_LINK_STATUS")
macdef GL_COLOR_BUFFER_BIT = $extval(GlClearMask, "GL_COLOR_BUFFER_BIT")
macdef GL_FALSE = $extval(GlBoolean, "GL_FALSE")
macdef GL_DYNAMIC_DRAW = $extval(GlEnum, "GL_DYNAMIC_DRAW")
macdef GL_FLOAT = $extval(GlEnum, "GL_FLOAT")
macdef GL_TRIANGLES = $extval(GlEnum, "GL_TRIANGLES")
macdef GL_SRC_ALPHA = $extval(GlEnum, "GL_SRC_ALPHA")
macdef GL_ONE_MINUS_SRC_ALPHA = $extval(GlEnum, "GL_ONE_MINUS_SRC_ALPHA")
macdef GL_TEXTURE0 = $extval(GlEnum, "GL_TEXTURE0")
macdef GL_RED = $extval(GlEnum, "GL_RED")
macdef GL_RGBA = $extval(GlEnum, "GL_RGBA")
macdef GL_UNSIGNED_BYTE = $extval(GlEnum, "GL_UNSIGNED_BYTE")
macdef GL_TEXTURE_MIN_FILTER = $extval(GlEnum, "GL_TEXTURE_MIN_FILTER")
macdef GL_TEXTURE_MAG_FILTER = $extval(GlEnum, "GL_TEXTURE_MAG_FILTER")
macdef GL_TEXTURE_WRAP_S = $extval(GlEnum, "GL_TEXTURE_WRAP_S")
macdef GL_TEXTURE_WRAP_T = $extval(GlEnum, "GL_TEXTURE_WRAP_T")
macdef GL_UNPACK_ALIGNMENT = $extval(GlEnum, "GL_UNPACK_ALIGNMENT")
macdef GL_UNPACK_ROW_LENGTH = $extval(GlEnum, "GL_UNPACK_ROW_LENGTH")
macdef GL_R8 = $extval(GlTextureValue, "GL_R8")
macdef GL_RGBA8 = $extval(GlTextureValue, "GL_RGBA8")
macdef GL_LINEAR = $extval(GlTextureValue, "GL_LINEAR")
macdef GL_CLAMP_TO_EDGE = $extval(GlTextureValue, "GL_CLAMP_TO_EDGE")

(* ---- Shaders and programs --------------------------------------------------------- *)

fun glCreateShader(kind: GlShaderKind):<!wrt> GlShader = "mac#"
(* The two texts at l, one after the other, are the source; lengths is the_null_ptr, for texts that end with a NUL. *)
fun glShaderSource{l:addr}(
    texts: !(@[string][2]) @ l | shader: GlShader,
    count: int(2),
    sources: ptr(l),
    lengths: ptr
):<!wrt> void = "mac#"
fun glCompileShader(shader: GlShader):<!wrt> void = "mac#"
fun glGetShaderiv(shader: GlShader, what: GlShaderStatus, answer: &int >> _):<!wrt> void = "mac#"
(* At most room bytes of what the compiler said, the NUL at their end among them, go to text; written is
   the_null_ptr when their number is not asked for. *)
fun glGetShaderInfoLog(shader: GlShader, room: int, written: ptr, text: ptr):<!wrt> void = "mac#"
fun glDeleteShader(shader: GlShader):<!wrt> void = "mac#"
fun glCreateProgram():<!wrt> GlProgram = "mac#"
fun glAttachShader(prog: GlProgram, shader: GlShader):<!wrt> void = "mac#"
fun glLinkProgram(prog: GlProgram):<!wrt> void = "mac#"
fun glGetProgramiv(prog: GlProgram, what: GlProgramStatus, answer: &int >> _):<!wrt> void = "mac#"
fun glGetProgramInfoLog(prog: GlProgram, room: int, written: ptr, text: ptr):<!wrt> void = "mac#"
fun glDeleteProgram(prog: GlProgram):<!wrt> void = "mac#"
fun glUseProgram(prog: GlProgram):<!wrt> void = "mac#"

fun glGetUniformLocation(prog: GlProgram, name: string):<!wrt> UniformLoc = "mac#"
fun glUniform2f(loc: UniformLoc, x: float, y: float):<!wrt> void = "mac#"
fun glUniform4f(loc: UniformLoc, x: float, y: float, z: float, w: float):<!wrt> void = "mac#"
fun glUniform1i(loc: UniformLoc, v: int):<!wrt> void = "mac#"

(* ---- The frame -------------------------------------------------------------------- *)

fun glViewport(x: int, y: int, w: int, h: int):<!wrt> void = "mac#"
fun glClearColor(r: float, g: float, b: float, a: float):<!wrt> void = "mac#"
fun glClear(mask: GlClearMask):<!wrt> void = "mac#"
fun glEnable(what: GlCapability):<!wrt> void = "mac#"
fun glDisable(what: GlCapability):<!wrt> void = "mac#"
fun glBlendFunc(source: GlEnum, ground: GlEnum):<!wrt> void = "mac#"
fun glScissor(x: int, y: int, w: int, h: int):<!wrt> void = "mac#"
fun glDrawArrays(mode: GlEnum, first: int, count: int):<!wrt> void = "mac#"
fun glFinish():<!wrt> void = "mac#"

(* ---- Vertices --------------------------------------------------------------------- *)

fun glGenVertexArrays(n: int, a: &GlVertexArray >> _):<!wrt> void = "mac#"
fun glDeleteVertexArrays(n: int, a: &GlVertexArray):<!wrt> void = "mac#"
fun glBindVertexArray(a: GlVertexArray):<!wrt> void = "mac#"
fun glGenBuffers(n: int, b: &GlBuffer >> _):<!wrt> void = "mac#"
fun glDeleteBuffers(n: int, b: &GlBuffer):<!wrt> void = "mac#"
fun glBindBuffer(target: GlBufferTarget, b: GlBuffer):<!wrt> void = "mac#"
fun glBufferData(target: GlBufferTarget, size: lint, data: ptr, usage: GlEnum):<!wrt> void = "mac#"
fun glBufferSubData(target: GlBufferTarget, off: lint, size: lint, data: ptr):<!wrt> void = "mac#"
fun glEnableVertexAttribArray(i: uint):<!wrt> void = "mac#"
(* start is a place in the buffer that is bound, which OpenGL takes in the form of a pointer:
   gl_buffer_offset makes it from the bytes before it. *)
fun glVertexAttribPointer(
    i: uint,
    size: int,
    ty: GlEnum,
    normalized: GlBoolean,
    stride: int,
    start: ptr
):<!wrt> void = "mac#"
fun gl_buffer_offset{n:nat}(bytes: int(n)):<> ptr = "mac#anth_buffer_offset"

(* ---- Textures --------------------------------------------------------------------- *)

fun gl_texture_same(a: GpuTexState, b: GpuTexState):<> bool = "mac#atspre_g0uint_eq_uint"
fun glGenTextures(n: int, t: &GpuTexState >> _):<!wrt> void = "mac#"
fun glDeleteTextures(n: int, t: &GpuTexState):<!wrt> void = "mac#"
fun glActiveTexture(unit: GlEnum):<!wrt> void = "mac#"
fun glBindTexture(target: GlTextureTarget, t: GpuTexState):<!wrt> void = "mac#"
fun glTexParameteri(target: GlTextureTarget, name: GlEnum, v: GlTextureValue):<!wrt> void = "mac#"
fun glTexImage2D(
    target: GlTextureTarget,
    level: int,
    internal: GlTextureValue,
    w: int,
    h: int,
    border: int,
    format: GlEnum,
    ty: GlEnum,
    data: ptr
):<!wrt> void = "mac#"
fun glTexSubImage2D(
    target: GlTextureTarget,
    level: int,
    x: int,
    y: int,
    w: int,
    h: int,
    format: GlEnum,
    ty: GlEnum,
    data: ptr
):<!wrt> void = "mac#"
fun glCopyTexSubImage2D(
    target: GlTextureTarget,
    level: int,
    xoff: int,
    yoff: int,
    x: int,
    y: int,
    w: int,
    h: int
):<!wrt> void = "mac#"
fun glPixelStorei(name: GlEnum, v: int):<!wrt> void = "mac#"

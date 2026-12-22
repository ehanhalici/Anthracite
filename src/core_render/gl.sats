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

fun col_rgba(r: int, g: int, b: int, a: int): uint = "mac#col_rgba"
fun col_bg(): uint = "mac#col_bg"
fun col_bar(): uint = "mac#col_bar"
fun col_side(): uint = "mac#col_side"
fun col_surface(): uint = "mac#col_surface"
fun col_surface_hi(): uint = "mac#col_surface_hi"
fun col_tab_hover(): uint = "mac#col_tab_hover"
fun col_text(): uint = "mac#col_text"
fun col_white(): uint = "mac#col_white"
fun col_muted(): uint = "mac#col_muted"
fun col_gutter(): uint = "mac#col_gutter"
fun col_accent(): uint = "mac#col_accent"
fun col_accent_hi(): uint = "mac#col_accent_hi"
fun col_accent_soft(): uint = "mac#col_accent_soft"
fun col_heading(): uint = "mac#col_heading"
fun col_link(): uint = "mac#col_link"
fun col_code(): uint = "mac#col_code"
fun col_codebg(): uint = "mac#col_codebg"
fun col_quote(): uint = "mac#col_quote"
fun col_tag(): uint = "mac#col_tag"
fun col_highbg(): uint = "mac#col_highbg"
fun col_hightxt(): uint = "mac#col_hightxt"
fun col_math(): uint = "mac#col_math"
fun col_caret(): uint = "mac#col_caret"
fun col_sel(): uint = "mac#col_sel"
fun col_line(): uint = "mac#col_line"
fun col_task(): uint = "mac#col_task"
fun col_fm(): uint = "mac#col_fm"
fun col_menu(): uint = "mac#col_menu"
fun col_danger(): uint = "mac#col_danger"
fun col_danger_soft(): uint = "mac#col_danger_soft"
fun col_overlay(): uint = "mac#col_overlay"
fun col_tree_guide(): uint = "mac#col_tree_guide"
fun col_scroll_thumb(): uint = "mac#col_scroll_thumb"
fun col_clear(): uint = "mac#col_clear"
fun col_menu_pane(): uint = "mac#col_menu_pane"
fun col_flash_line(): uint = "mac#col_flash_line"
fun col_flash_word(): uint = "mac#col_flash_word"
fun col_match_badge(): uint = "mac#col_match_badge"
fun col_match_badge_text(): uint = "mac#col_match_badge_text"
fun col_row_flash(): uint = "mac#col_row_flash"
fun col_press_overlay(): uint = "mac#col_press_overlay"
fun col_shadow_strong(): uint = "mac#col_shadow_strong"
fun col_shadow_soft(): uint = "mac#col_shadow_soft"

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

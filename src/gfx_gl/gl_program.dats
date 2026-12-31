(* The programs of the OpenGL device: compiled and linked by the driver, which also says why it does
   not take one. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
#include "foundation/checked_ix.hats"

staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
staload "gfx_gl/gpu_state.sats"
staload "gfx_gl/gl.sats"
staload "gfx_gl/shader_sources.sats"
staload "gfx_gl/gl_program.sats"

(* What the driver says of a text it refuses is cut to this, its NUL included. *)
macdef INFO_LOG_BYTES = 1024

(* The log line of a refusal, written at once: its start and what the driver said, in quotes. *)
fn refusal_note(start: string, said: BufN(1024)):<1> void = let
    val said = buf_index_close(said)
    val () = buf_trim_nul(said)
    var line = buf_make(INFO_LOG_BYTES)
    val () = buf_push_cstr(line, start)
    val () = buf_push_cstr(line, buf_cstr(said))
    val () = buf_push_cstr(line, "\"\n")
    val () = buf_terminate(line)
    val () = prerr_string(buf_cstr(line))
    val () = buf_free(line)
in
    buf_free(said)
end

(* Whether the shader compiled; what kept it from compiling is logged. *)
fn shader_compiled(shader: GlShader):<1> bool = let
    var status: int = 0
    val () = glGetShaderiv(shader, GL_COMPILE_STATUS, status)
in
    if int_word(status) <> 0 then
        true
    else let
        val said = bufn_make(INFO_LOG_BYTES)
        val () = glGetShaderInfoLog(shader, INFO_LOG_BYTES, the_null_ptr, bufn_ptr(said))
        val () = refusal_note("event=shader_compile status=failed log=\"", said)
    in
        false
    end
end

(* Whether the program linked; what kept it from linking is logged. *)
fn program_linked(prog: GlProgram):<1> bool = let
    var status: int = 0
    val () = glGetProgramiv(prog, GL_LINK_STATUS, status)
in
    if int_word(status) <> 0 then
        true
    else let
        val said = bufn_make(INFO_LOG_BYTES)
        val () = glGetProgramInfoLog(prog, INFO_LOG_BYTES, the_null_ptr, bufn_ptr(said))
        val () = refusal_note("event=program_link status=failed log=\"", said)
    in
        false
    end
end

(* A shader, and whether its text compiled. *)
typedef ShaderMade = @{
    name = GlShader,
    compiled = bool
}

(* The texts at l are the whole source of the shader. *)
fn source_give{l:addr}(texts: !(@[string][2]) @ l | shader: GlShader, at: ptr(l)):<!wrt> void =
    glShaderSource(texts | shader, 2, at, the_null_ptr)

fn shader_make(kind: GlShaderKind, source: string):<1> ShaderMade = let
    val shader = glCreateShader(kind)
    var texts = @[string] (SHADER_START, source)
    val () = source_give(view@ texts | shader, addr@ texts)
    val () = glCompileShader(shader)
in
    @{name = shader, compiled = shader_compiled(shader)}
end

(* A program is linked, and the link's own refusal logged, whether or not its shaders compiled. *)
implement program_build(vertex, fragment) = let
    val vertex = shader_make(GL_VERTEX_SHADER, vertex)
    val fragment = shader_make(GL_FRAGMENT_SHADER, fragment)
    val prog = glCreateProgram()
    val () = glAttachShader(prog, vertex.name)
    val () = glAttachShader(prog, fragment.name)
    val () = glLinkProgram(prog)
    val linked = program_linked(prog)
    val () = glDeleteShader(vertex.name)
    val () = glDeleteShader(fragment.name)
in
    if vertex.compiled andalso fragment.compiled andalso linked then
        ProgramReady(prog)
    else let
        val () = glDeleteProgram(prog)
    in
        ProgramRefused()
    end
end

implement program_drop(built) =
    case+ built of
    | ~ProgramReady(prog) => glDeleteProgram(prog)
    | ~ProgramRefused() => ()

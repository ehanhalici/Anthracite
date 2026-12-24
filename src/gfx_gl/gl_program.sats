(* One program of the card, made of the text of its two shaders. *)
staload "gfx_gl/gpu_state.sats"

datavtype ProgramBuilt =
    | ProgramReady of GlProgram
    (* a shader did not compile or the program did not link: logged, and nothing of it is kept *)
    | ProgramRefused of ()

(* Needs a current context. *)
fun program_build(vertex: string, fragment: string):<1> ProgramBuilt
(* A program that is not to be used after all. *)
fun program_drop(built: ProgramBuilt):<!wrt> void

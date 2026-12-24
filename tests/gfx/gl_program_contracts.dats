(* The runner of tests/gfx/verify_gl_program.py: opens the window and its renderer, then builds one program
   of the vertex shader argv[1] and the fragment shader argv[2], when they are given. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "gfx_gl/gl_program.sats"
#include "support/test_window.hats"

fun built_word(built: !ProgramBuilt): string =
    case+ built of
    | ProgramReady(_) => "ready"
    | ProgramRefused() => "refused"

fun tell_program(vertex: string, fragment: string): void = let
    val before = mem_live()
    val built = program_build(vertex, fragment)
    val () = println!("program=", built_word(built))
    val () = program_drop(built)
in
    println!("kept=", mem_live() - before)
end

implement main(argc, argv) =
    case+ test_window_open() of
    | ~TestWindowNone() => let
            val () = println!("window=none")
        in
            0
        end
    | ~TestWindowOpen(p, r) => let
            val () = println!("window=open")
            val () =
                if argc = 3 then
                    tell_program(argv[1], argv[2])
                else
                    ()
            val () = test_window_close(p, r)
        in
            0
        end

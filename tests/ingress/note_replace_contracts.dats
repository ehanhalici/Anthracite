(* The runner of tests/ingress/verify_note_replace.py: replaces the note at argv[1] by argv[3] through
   the door (NeedReplace) and prints how it ended. argv[2] is what the note held when it was read, or
   -new when there was none. The script writes to the note at the system calls of this process. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "support/test_os_airlock.sats"

fun bytes_of(s: string): Buf = let
    var b: Buf = buf_make(16)
    val () = buf_push_cstr(b, s)
in
    b
end

fun replace_at(pf: !Ingress | path: string, was: NoteWas, text: string): void =
    case+ answer_replaced(ingress_answer(pf | NeedReplace(need_path(path), was, bytes_of(text)))) of
    | ~NoteReplaceDone(stamp, changes) =>
        println!("event=note_replace status=done changes=", changes, " inode=", stamp.inode)
    | ~NoteReplaceForeign() => println!("event=note_replace status=foreign")
    | ~NoteReplaceGone() => println!("event=note_replace status=gone")
    | ~NoteReplaceFailed(e) =>
        println!("event=note_replace status=failed reason=", ingress_error_name(e))

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if not(ieq(argument_count(), 4)) then
            println!("event=note_replace status=failed reason=usage")
        else if cstr_same(argument_at(2), "-new") then
            replace_at(pf | argument_at(1), NoteWasAbsent(), argument_at(3))
        else
            replace_at(pf | argument_at(1), NoteWasBytes(bytes_of(argument_at(2))), argument_at(3))
    prval () = ingress_close(pf)
in
    println!("event=note_replace buf_errors=", test_miss(ieq(before, mem_live())))
end

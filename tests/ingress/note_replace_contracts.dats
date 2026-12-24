(* The runner of tests/ingress/verify_note_replace.py and verify_note_kill.py, through the door:
     <note> <was> <text>    replaces the note (NeedReplace) and prints how it ended; was is what the note held
                            when it was read, or -new when there was none
     -save <note> <word>    saves "<word> 1", "<word> 2", ... over what it reads, until it is killed, and
                            tells each step before and after it is made
     -open <folder>         recovers what saves left there, as the opening of a vault does
   The scripts write to the note meanwhile. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ingress/note_recovery.sats"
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
    | ~NoteReplaceBoth(stamp, changes, kept) => let
            val () = println!(
                "event=note_replace status=both changes=",
                changes,
                " inode=",
                stamp.inode,
                " kept=",
                buf_cstr(kept)
            )
        in
            buf_free(kept)
        end
    | ~NoteReplaceForeign() => println!("event=note_replace status=foreign")
    | ~NoteReplaceGone() => println!("event=note_replace status=gone")
    | ~NoteReplaceFailed(e) =>
        println!("event=note_replace status=failed reason=", ingress_error_name(e))

(* ---- Saves without an end ---- *)

(* The line goes out at once: the process is killed at any moment. *)
fun told(word: string, text: !Buf): void = let
    val () = println!(word, " ", buf_cstr(text))
in
    fileref_flush(stdout_ref)
end

fun ended_word(r: NoteReplaced): string =
    case+ r of
    | ~NoteReplaceDone(_, _) => "done"
    | ~NoteReplaceBoth(_, _, kept) => let
            val () = buf_free(kept)
        in
            "done"
        end
    | ~NoteReplaceForeign() => "foreign"
    | ~NoteReplaceGone() => "gone"
    | ~NoteReplaceFailed(_) => "failed"

fun note_was(pf: !Ingress | path: string): NoteWas =
    case+ answer_file(ingress_answer(pf | NeedFile(need_path(path), INGRESS_NOTE_MAX_BYTES))) of
    | ~FileBytes(b) => let
            val () = buf_terminate(b)
            val () = told("over", b)
        in
            NoteWasBytes(b)
        end
    | ~FileMissing() => NoteWasAbsent()
    | ~FileRejected(_) => NoteWasAbsent()

#define SAVES_MAX 1000000

(* Six digits, the leading zeros too. *)
fun digits{v:nat | v <= SAVES_MAX}(b: &Buf >> _, v: int(v)): void = let
    val () = buf_push(b, 48 + v / 100000 % 10)
    val () = buf_push(b, 48 + v / 10000 % 10)
    val () = buf_push(b, 48 + v / 1000 % 10)
    val () = buf_push(b, 48 + v / 100 % 10)
    val () = buf_push(b, 48 + v / 10 % 10)
in
    buf_push(b, 48 + v % 10)
end

fun saves{k:nat | k <= SAVES_MAX} .<SAVES_MAX-k>. (
    pf: !Ingress | path: string,
    word: string,
    number: int(k)
): void =
    if number < SAVES_MAX then let
        var text: Buf = need_path(word)
        val () = buf_push(text, 32)
        val () = digits(text, number)
        val () = buf_terminate(text)
        val was = note_was(pf | path)
        val answer = ingress_answer(pf | NeedReplace(need_path(path), was, need_path_of(text)))
        val () = told(ended_word(answer_replaced(answer)), text)
        val () = buf_free(text)
    in
        saves(pf | path, word, number + 1)
    end

(* ---- The opening of a vault ---- *)

fun recovered_told{n:nat} .<n>. (notes: Recovered(n)): void =
    case+ notes of
    | ~RecoveredNil() => ()
    | ~RecoveredCons(path, rest) => let
            val () = told("recovered", path)
            val () = buf_free(path)
        in
            recovered_told(rest)
        end

fun open_at(pf: !Ingress | folder: string): void = let
    val vault = need_path(folder)
    val () = recovered_told(ingress_recover_notes(pf | vault))
in
    buf_free(vault)
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val () =
        if ieq(argument_count(), 3) andalso cstr_same(argument_at(1), "-open") then
            open_at(pf | argument_at(2))
        else if not(ieq(argument_count(), 4)) then
            println!("event=note_replace status=failed reason=usage")
        else if cstr_same(argument_at(1), "-save") then
            saves(pf | argument_at(2), argument_at(3), 1)
        else if cstr_same(argument_at(2), "-new") then
            replace_at(pf | argument_at(1), NoteWasAbsent(), argument_at(3))
        else
            replace_at(pf | argument_at(1), NoteWasBytes(bytes_of(argument_at(2))), argument_at(3))
    prval () = ingress_close(pf)
in
    println!("event=note_replace buf_errors=", test_miss(ieq(before, mem_live())))
end

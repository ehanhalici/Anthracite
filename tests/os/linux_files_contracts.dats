(* The runner of tests/os/verify_linux_files.py: the calls of os/files.sats only Linux has, on the paths of
   the command line. argv[1] names the call, each answer is one line. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"

(* The path of the copy as it is used: a C string whose length was never set. *)
fun copy_print(copy: Buf): void = let
    val () = println!("copy=", buf_cstr(copy), " length=", buf_len(copy))
in
    buf_free(copy)
end

(* The names of the copies of the notes at argv[i] and on; nothing is made for them. *)
fun names_print{n,i:nat | i <= n} .<n-i>. (count: int(n), i: int(i)): void =
    if i < count then let
        val () = copy_print(vfs_name_of(argument_at(i)))
    in
        names_print(count, i + 1)
    end else
        ()

fun birth_print(path: string): void = let
    var seconds: llint = ~7LL
    var nanoseconds: SubSecond = 7
    val known = birth_time(path, seconds, nanoseconds)
in
    println!("birth known=", known, " seconds=", seconds, " nanoseconds=", nanoseconds)
end

fun kept_name(kept: BirthKeeping): string =
    case+ kept of
    | BirthKept() => "kept"
    | BirthNotKept() => "not_kept"
    | BirthNoTimeRecord() => "no_time_record"

fun kept_print(path: string): void = let
    var seconds: llint = ~7LL
    var nanoseconds: SubSecond = 7
    val kept = kept_birth_time(path, seconds, nanoseconds)
in
    println!("kept ", kept_name(kept), " seconds=", seconds, " nanoseconds=", nanoseconds)
end

fun ended_print(name: string, end_of: Effected): void =
    case+ end_of of
    | ~EffectDone() => println!(name, " done")
    | ~EffectFailed(e) => println!(name, " failed reason=", ingress_error_name(e))

(* A time before 1970, whose seconds are below 0, with the last nanosecond of a second. *)
fun keep_print(path: string): void = ended_print("keep", keep_birth_time(path, ~86401LL, 999999999))

fun asked(call: string, count: Nat): void =
    if cstr_same(call, "names") then
        (if count >= 2 then names_print(count, 2) else ())
    else if cstr_same(call, "folder") then
        copy_print(vfs_path_of(argument_at(2)))
    else if cstr_same(call, "birth") then
        birth_print(argument_at(2))
    else if cstr_same(call, "kept") then
        kept_print(argument_at(2))
    else if cstr_same(call, "keep") then
        keep_print(argument_at(2))
    else if cstr_same(call, "swap") then
        ended_print("swap", swap_paths(argument_at(2), argument_at(3)))
    else if cstr_same(call, "new") then
        ended_print("new", rename_new(argument_at(2), argument_at(3)))
    else
        println!("event=linux_files status=failed reason=usage")

implement main0() = let
    val before = mem_live()
    val () = asked(argument_at(1), argument_count())
in
    println!("event=linux_files buf_errors=", test_miss(before = mem_live()))
end

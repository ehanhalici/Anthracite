(* The runner of tests/ingress/verify_file_calls.py: one call of os/files.sats, or the lock of
   os/instance_lock.sats, per run, as argv[1] says, on the paths after it, and how it ended. The script makes the files, makes the system calls fail and
   looks at the disk afterwards. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "mem.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/instance_lock.sats"
staload "os/process.sats"
staload "os/selftest_fixture.sats"
staload "support/test_os_airlock.sats"

fun told(r: Effected): void =
    case+ r of
    | ~EffectDone() => println!("event=file_calls status=done")
    | ~EffectFailed(e) => println!("event=file_calls status=failed reason=", ingress_error_name(e))

(* A whole number of the command line; what is none is 0. *)
fun count_at(i: Nat): Nat = let
    val n = airlock_int(c_atoi(argument_at(i)))
in
    if n > 0 then n else 0
end

(* n bytes, 'a' to 'z' over and over. *)
fun letters{n:nat} .<n>. (b: &Buf >> _, n: int(n), k: natLt(26)): void =
    if n > 0 then let
        val () = buf_push(b, 97 + k)
        val next = (if k < 25 then k + 1 else 0): natLt(26)
    in
        letters(b, n - 1, next)
    end

fun write_letters(path: string, n: Nat): void = let
    var b: Buf = buf_make(n + 1)
    val () = letters(b, n, 0)
    val () = told(write_file(path, b))
in
    buf_free(b)
end

fun read_told(r: TextFileResult): void =
    case+ r of
    | ~TextFile(b) => let
            val () = println!("event=file_calls status=done bytes=", buf_len(b))
        in
            buf_free(b)
        end
    | ~TextFileError(e) => println!("event=file_calls status=failed reason=", ingress_error_name(e))

(* The entries of the open directory d with their kinds, the hidden ones too: at most n. *)
fun list_open{n:nat} .<n>. (d: ptr, n: int(n)): void = let
    val room = bufn_make(DIR_NAME_BYTES)
    val entry = dir_next_entry(d, room, DIR_NAME_BYTES)
    val name = buf_index_close(room)
    val () = buf_trim_nul(name)
    val () = buf_terminate(name)
    val more = (
        case+ entry of
        | ~DirNextEnd() => let
                val () = println!("event=file_calls status=done")
            in
                false
            end
        | ~DirNextFailed(e) => let
                val () = println!("event=file_calls status=failed reason=", ingress_error_name(e))
            in
                false
            end
        | ~DirNextFile() => let
                val () = println!("file=", buf_cstr(name))
            in
                true
            end
        | ~DirNextSub() => let
                val () = println!("sub=", buf_cstr(name))
            in
                true
            end
        | ~DirNextUnknown() => let
                val () = println!("unknown=", buf_cstr(name))
            in
                true
            end
    ): bool
    val () = buf_free(name)
in
    if more then if n > 0 then list_open(d, n - 1)
end

fun list_at(path: string): void = let
    var d: ptr?
in
    case+ open_dir(path, d) of
    | ~DirIsOpen() => let
            val () = list_open(d, 100000)
        in
            dir_close(d)
        end
    | ~DirIsAbsent() => println!("event=file_calls status=absent")
    | ~DirNotOpened(e) => println!("event=file_calls status=refused reason=", ingress_error_name(e))
end

(* The working directory in a room of n bytes, of the 4096 the buffer has. *)
fun cwd_told(n: Nat): void = let
    val room = bufn_make(4096)
    val given = (
        if n <= 4096 then
            working_directory(room, n)
        else
            false
    ): bool
    val b = buf_index_close(room)
    val () = buf_trim_nul(b)
    val () = buf_terminate(b)
    val () =
        if given then
            println!("event=file_calls status=done path=", buf_cstr(b))
        else
            println!("event=file_calls status=failed")
in
    buf_free(b)
end

fun variable_or_none(name: string): string = let
    val value = environment_value(name)
in
    if stropt_is_some(value) then
        stropt_unsome(value)
    else
        "(none)"
end

(* Waits for a file at path, at most n times a millisecond. *)
fun wait_for{n:nat} .<n>. (path: string, n: int(n)): bool =
    if path_exists(path) then
        true
    else if n > 0 then let
        val waited = pause_microseconds(1000)
    in
        wait_for(path, n - 1)
    end else
        false

(* Two directories of a self test. The path of the first goes to the file told; the script then puts a
   tree in it and makes the file ready, and the program ends. *)
fun fixture_told(told_path: string, ready_path: string): void = let
    var first: Buf = buf_make(1)
    var second: Buf = buf_make(1)
    val opened = selftest_fixture_open(first)
    val again = selftest_fixture_open(second)
    val () = println!("first=", buf_cstr(first))
    val () = println!("second=", buf_cstr(second))
    val () = println!("config=", variable_or_none("ANTHRACITE_CONFIG_DIR"))
    val () = println!("opened=", opened andalso again)
    val () = told(write_file(told_path, first))
    val () = println!("ready=", wait_for(ready_path, 60000))
    val () = buf_free(first)
in
    buf_free(second)
end

fun lock_told(asked: !LockTry): void =
    case+ asked of
    | LockTaken(_) => println!("lock=taken")
    | LockTakenBy(pid) => println!("lock=busy pid=", pid)
    | LockNoFile() => println!("lock=none")

fun lock_done(asked: LockTry): void =
    case+ asked of
    | ~LockTaken(hold) => instance_unlock(hold)
    | ~LockTakenBy(_) => ()
    | ~LockNoFile() => ()

(* The lock at path, and the question of a second one while it is held: the program then says so in the
   file told and waits for the file ready. It gives the lock back and takes it once more. *)
fun lock_asked(path: string, told_path: string, ready_path: string): void = let
    val first = instance_lock(path)
    val second = instance_lock(path)
    val () = lock_told(first)
    val () = lock_told(second)
    val () = lock_done(second)
    val () = told(create_empty_file(told_path))
    val () = println!("ready=", wait_for(ready_path, 60000))
    val () = lock_done(first)
    val again = instance_lock(path)
    val () = lock_told(again)
in
    lock_done(again)
end

fun run_op(name: string): void =
    if cstr_same(name, "write") then
        write_letters(argument_at(2), count_at(3))
    else if cstr_same(name, "empty") then
        told(create_empty_file(argument_at(2)))
    else if cstr_same(name, "copy") then
        told(copy_file(argument_at(2), argument_at(3)))
    else if cstr_same(name, "read") then
        read_told(text_file_read(argument_at(2)))
    else if cstr_same(name, "head") then
        read_told(text_file_read_head(argument_at(2), count_at(3)))
    else if cstr_same(name, "list") then
        list_at(argument_at(2))
    else if cstr_same(name, "cwd") then
        cwd_told(count_at(2))
    else if cstr_same(name, "fixture") then
        fixture_told(argument_at(2), argument_at(3))
    else if cstr_same(name, "lock") then
        lock_asked(argument_at(2), argument_at(3), argument_at(4))
    else
        println!("event=file_calls status=failed reason=usage")

implement main0() = let
    val before = mem_live()
    val () = run_op(argument_at(1))
in
    println!("event=file_calls buf_errors=", test_miss(ieq(before, mem_live())))
end

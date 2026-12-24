(* File steps a harness takes on its own fixtures, with the status word it compares: 0 done, ~1 not (1 and
   0 for the questions and the write). *)
#ifndef ANTHRACITE_TEST_FILES_HATS
#define ANTHRACITE_TEST_FILES_HATS

staload "mem.sats"
staload "effect/need.sats"
staload "os/files.sats"
staload "os/process.sats"

fun test_status(e: Effected): int =
    case+ e of
    | ~EffectDone() => 0
    | ~EffectFailed(_) => ~1

fun fs_mkdir(path: string): int = test_status(make_dir(path))

fun fs_unlink(path: string): int = test_status(unlink_file(path))

fun fs_rmdir(path: string): int = test_status(remove_dir(path))

fun fs_exists(path: string): int = if path_exists(path) then 1 else 0

fun fs_isdir(path: string): int = if path_is_dir(path) then 1 else 0

fun fs_size(path: string): int = file_size(path)

(* The first n bytes at p become the file. *)
fun fs_atomic_write(path: string, p: ptr, n: Nat): int = let
    var b: Buf = buf_make(n + 1)
    val () = buf_append(b, p, n)
    val written = fs_write_buf(path, b, n)
    val () = buf_free(b)
in
    written
end

(* The variable, an empty string when it is not set. *)
fun c_getenv(name: string): string = let
    val v = environment_value(name)
in
    if stropt_is_some(v) then stropt_unsome(v) else ""
end

#endif

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/selftest_fixture.sats"

macdef FIXTURE_ROOT_CAPACITY_BYTES = 256

implement selftest_fixture_open(root) = let
    val () = buf_ensure(root, FIXTURE_ROOT_CAPACITY_BYTES)
    val ok = fs_make_temp_dir(buf_ptr(root), buf_cap(root))
    val () =
        if ieq(ok, 1) then
            buf_trim_nul(root)
        else
            buf_clear(root)
    val () =
        if ieq(ok, 0) then
            println!("event=selftest_fixture status=failed")
        else
            ()
in
    ieq(ok, 1)
end

(* The path is a root of at most FIXTURE_ROOT_CAPACITY_BYTES, a '/' and a short name; a longer
   name grows the buffer. *)
macdef FIXTURE_PATH_CAPACITY_BYTES = 512

fun append_c_text(dst: &Buf >> _, text: string): void =
    buf_push_cstr_range(dst, text, 0, c_strlen(text))

implement selftest_fixture_path(root, relative) = let
    var path = buf_make(FIXTURE_PATH_CAPACITY_BYTES)
    val () = append_c_text(path, root)
    val () = buf_push(path, CHAR_SLASH)
    val () = append_c_text(path, relative)
    val () = buf_terminate(path)
in
    path
end

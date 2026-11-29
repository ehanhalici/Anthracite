#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/nat_ix.hats"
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

(* A C string's length enters indexed code once; a negative length is rejected visibly and nothing is appended. *)
fun append_c_text(dst: &Buf >> _, text: string): void =
    case+ nat_ix(c_strlen(text)) of
    | ~Some_vt(length) => buf_append(dst, c_str_ptr(text), length)
    | ~None_vt() => println!("event=selftest_fixture_path status=rejected reason=negative_length")

implement selftest_fixture_path(root, relative) = let
    var path = buf_make(iadd(iadd(c_strlen(root), c_strlen(relative)), 2))
    val () = append_c_text(path, root)
    val () = buf_push(path, CHAR_SLASH)
    val () = append_c_text(path, relative)
    val () = buf_terminate(path)
in
    path
end

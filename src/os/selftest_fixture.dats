#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "effect/need.sats"
staload "os/fs_buf.sats"
staload "os/cstr.sats"
staload "os/selftest_fixture.sats"

macdef FIXTURE_ROOT_CAPACITY_BYTES = 256

implement selftest_fixture_open(root) = let
    val () = buf_ensure(root, FIXTURE_ROOT_CAPACITY_BYTES)
in
    case+ make_temp_dir(root) of
    | ~EffectDone() => let
            val () = buf_trim_nul(root)
        in
            true
        end
    | ~EffectFailed(_) => let
            val () = buf_clear(root)
            val () = println!("event=selftest_fixture status=failed")
        in
            false
        end
end

(* The path is a root of at most FIXTURE_ROOT_CAPACITY_BYTES, a '/' and a short name; a longer
   name grows the buffer. *)
macdef FIXTURE_PATH_CAPACITY_BYTES = 512

fn append_c_text(dst: &Buf >> _, text: string):<1> void = buf_push_cstr(dst, text)

implement selftest_fixture_path(root, relative) = let
    var path = buf_make(FIXTURE_PATH_CAPACITY_BYTES)
    val () = append_c_text(path, root)
    val () = buf_push(path, CHAR_SLASH)
    val () = append_c_text(path, relative)
    val () = buf_terminate(path)
in
    path
end

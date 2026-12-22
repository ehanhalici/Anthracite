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

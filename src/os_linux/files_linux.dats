(* The functions of os/files.sats a POSIX system has no call for. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/performance.sats"
staload "os/answers.sats"
staload "os/files.sats"
staload "os_linux/files_c.sats"
#include "foundation/checked_ix.hats"

(* Linux ABI values (fcntl.h, linux/fs.h). *)
macdef AT_FDCWD = ~100
macdef RENAME_NOREPLACE = 1
macdef RENAME_EXCHANGE = 2

implement swap_paths(a, b) =
    zero_is_done(int_word(os_renameat2(AT_FDCWD, a, AT_FDCWD, b, i2u(RENAME_EXCHANGE))))

implement rename_new(src, dst) =
    zero_is_done(int_word(os_renameat2(AT_FDCWD, src, AT_FDCWD, dst, i2u(RENAME_NOREPLACE))))

(* One count per metadata call, nothing when the counters are off. *)
fn note_metadata_call():<!ntm,!ref,!wrt> void = performance_note(PERF_FS_METADATA, 1)

implement birth_time(path, seconds, nanoseconds) = let
    var nanos: int = 0
    val () = note_metadata_call()
in
    if fs_birth(path, seconds, nanos) > 0 then let
        val () = nanoseconds := sub_second(int_word(nanos))
    in
        true
    end else
        false
end

implement kept_birth_time(path, seconds, nanoseconds) = let
    var nanos: int = 0
    val () = note_metadata_call()
    val found = fs_birth_attr_get(path, seconds, nanos)
in
    if found > 0 then let
        val () = nanoseconds := sub_second(int_word(nanos))
    in
        BirthKept()
    end else if found = 0 then
        BirthNotKept()
    else
        BirthNoTimeRecord()
end

implement keep_birth_time(path, seconds, nanoseconds) =
    zero_is_done(int_word(fs_birth_attr_set(path, seconds, nanoseconds)))

#define VFS_PATH_BYTES 512

implement vfs_path_of(path) = let
    val b = bufn_make(VFS_PATH_BYTES)
    val () = fs_vfs_path(path, bufn_ptr(b), VFS_PATH_BYTES - 1)
in
    buf_index_close(b)
end

implement vfs_name_of(path) = let
    val b = bufn_make(VFS_PATH_BYTES)
    val () = fs_vfs_name(path, bufn_ptr(b), VFS_PATH_BYTES - 1)
in
    buf_index_close(b)
end

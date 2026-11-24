#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "os/fs_buf.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "ingress/ingress.sats"

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absview). Kanit disi cast veya ham C yoktur:
   yetki yalnizca bir tip duzeyi isarettir, calisma zamaninda hicbir sey tasimaz. *)
assume Ingress = unit_v
assume WorkerIngress = unit_v

implement ingress_open() = (unit_v() | ())
primplement ingress_close(pf) = let prval unit_v() = pf in () end

implement ingress_worker_grant(pf | ) = (unit_v() | ())
primplement ingress_worker_return(pf, w) = let prval unit_v() = w in () end

implement ingress_error_name(e) = case+ e of
  | IngressIoFailed() => "io_failed"
  | IngressMissing() => "missing"
  | IngressTooLarge() => "too_large"
  | IngressBadUtf8() => "bad_utf8"
  | IngressOutOfRange() => "out_of_range"
  | IngressMalformed() => "malformed"

implement ingress_reject(kind, e, fallback) =
  println!("event=ingress kind=", kind, " status=rejected reason=", ingress_error_name(e), " fallback=", fallback)

(* ---- Files ---------------------------------------------------------------- *)

(* The one reader (os/fs_buf.dats text_file_read_max) under the capability: absent is not a
   failure; a file above limit is TooLarge; anything else that fails is IoFailed. *)
fun read_checked(path: string, limit: int): FileRead =
  case+ text_file_read_max(path, limit) of
  | ~TextFile(b) => FileBytes(b)
  | ~TextFileError(code) =>
    if ine(fs_exists(path), 1) then FileMissing()
    else if ieq(code, ~2) then FileRejected(IngressTooLarge())
    else FileRejected(IngressIoFailed())

implement ingress_read_file(pf | path, limit) = read_checked(path, limit)

(* The note's unsaved copy under /dev/shm/anthracite (os fs_vfs_path) is read in its
   place when it exists and is not empty, as doc_load does. *)
fun note_source(path: string, vfs: !Buf): string = let
  val () = fs_vfs_buf(path, vfs, 511)
  val vp = buf_cstr(vfs)
in
  if igt(c_strlen(vp), 0) andalso ieq(fs_exists(vp), 1) andalso igt(fs_size(vp), 0) then vp else path
end

fun read_note_at(path: string): NoteRead =
  case+ read_checked(path, INGRESS_NOTE_MAX_BYTES) of
  | ~FileMissing() => NoteMissing()
  | ~FileRejected(e) => NoteRejected(e)
  | ~FileBytes(b) => (case+ doc_note_admit(b) of
    | ~NoteAdmitted(note) => NoteRead(note)
    | ~NoteInvalidUtf8() => NoteRejected(IngressBadUtf8()))

implement ingress_read_note(pf | path) = let
  val vfs = buf_make(512)
  val r = read_note_at(note_source(path, vfs))
  val () = buf_free(vfs)
in r end

implement ingress_stat(pf | path) = let
  val size = fs_size(path)
in
  if ieq(fs_isdir(path), 1) then Stat(KindDir(), 0)
  else if ine(fs_exists(path), 1) then StatMissing()
  else let val [n:int] n = airlock_int(size) in
    if n >= 0 then Stat(KindFile(), n) else StatRejected(IngressOutOfRange()) end
end

implement ingress_is_dir(pf | path) = ieq(fs_isdir(path), 1)
implement ingress_exists(pf | path) = ieq(fs_exists(path), 1)

implement ingress_dir_open(pf | path) = let
  val d = dir_open(path)
in
  if d = 0 then None_vt()
  else let
    var parent = buf_make(64)
    val () = buf_push_cstr_range(parent, path, 0, c_strlen(path))
  in Some_vt(IngressDirOf(d, parent)) end
end

(* An entry whose kind the directory does not report is asked of the file system by its full path. *)
fun entry_kind(parent: !Buf, name: !Buf, isdir: int): DirEntry =
  if ieq(isdir, 1) then DirSub()
  else if ieq(isdir, 0) then DirFile()
  else let
    var full = buf_make(iadd(iadd(buf_len(parent), buf_len(name)), 2))
    val () = buf_append_at(full, parent, 0, buf_len(parent))
    val () = buf_push(full, 47)
    val () = buf_append_at(full, name, 0, buf_len(name))
    val () = buf_terminate(full)
    val sub = ieq(fs_isdir(buf_cstr(full)), 1)
    val () = buf_free(full)
  in if sub then DirSub() else DirFile() end

implement ingress_dir_next(pf | d, name) = let
  val+ @IngressDirOf(handle, parent) = d
  var isdir: int = ~1
  val () = buf_ensure(name, INGRESS_NAME_MAX + 1)
  val got = dir_next_buf(handle, name, INGRESS_NAME_MAX, isdir)
  val () = buf_trim_nul(name)
  val r = (if got = 1 then entry_kind(parent, name, isdir) else DirEnd()): DirEntry
  prval () = fold@(d)
in r end

implement ingress_dir_close(pf | d) = let
  val+ ~IngressDirOf(handle, parent) = d
  val () = dir_close(handle)
in buf_free(parent) end

(* ---- Configuration -------------------------------------------------------- *)

fun ensure_dir_at(path: string): bool =
  if ieq(fs_exists(path), 1) then true
  else if ieq(fs_mkdir(path), 0) then true
  else ieq(fs_exists(path), 1)

implement ingress_ensure_dir(pf | path) = ensure_dir_at(path)

fun push_str(b: &Buf >> Buf, s: string): void = let
  val () = buf_push_cstr_range(b, s, 0, c_strlen(s))
in buf_terminate(b) end

(* <home>/.config, then <home>/.config/anthracite (home "" is the working directory). *)
fun home_config_dir(b: &Buf >> Buf, home: string): bool = let
  val () = if igt(c_strlen(home), 0) then (push_str(b, home); push_str(b, "/.config"))
           else push_str(b, ".config")
  val made_config = ensure_dir_at(buf_cstr(b))
  val () = push_str(b, "/anthracite")
  val made_app = ensure_dir_at(buf_cstr(b))
in made_config andalso made_app end

implement ingress_config_dir(pf | dst) = let
  val () = buf_clear(dst)
  val override = c_getenv("ANTHRACITE_CONFIG_DIR")
in
  if igt(c_strlen(override), 0) then let
    val () = push_str(dst, override)
  in ensure_dir_at(buf_cstr(dst)) end
  else home_config_dir(dst, c_getenv("HOME"))
end

implement ingress_write_file(pf | path, b, n) = ieq(fs_write_buf(path, b, n), 1)
implement ingress_rename(pf | src, dst) = ieq(fs_rename(src, dst), 0)
implement ingress_unlink(pf | path) = ieq(fs_unlink(path), 0)
implement ingress_mkdir(pf | path) = ieq(fs_mkdir(path), 0)
implement ingress_rmdir(pf | path) = ieq(fs_rmdir(path), 0)

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "data_ast/document/doc.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "os/fs.sats"
staload "mem.sats"
staload "os/fs_buf.sats"
staload "os/cstr.sats"
staload "effect/need.sats"
staload "data_text/source/text_source.sats"
macdef EMBED_SOURCE_PATH_BYTES = 512
implement embedded_source_stamp(path) = let
  val buffer=buf_make(EMBED_SOURCE_PATH_BYTES)
  val ()=fs_vfs_buf(path,buffer,isub(EMBED_SOURCE_PATH_BYTES,1))
  val shadow=fs_file_stamp(buf_cstr(buffer))
  val active=shadow.exists andalso shadow.length > 0L
  val effective=if active then shadow else fs_file_stamp(path)
  val ()=buf_free(buffer)
in @{file=effective,shadow=active} end
implement embedded_source_equal(a,b) = a.shadow = b.shadow andalso fs_file_stamp_equal(a.file,b.file)

(* Not yet a request (the renderer still reads, tools/lint/ingress.toml): the embedded note as
   the door reads a note (its unsaved copy when there is one and it is not empty, valid
   UTF-8), then built by doc_load_read. *)
fun embedded_note(path: string): NoteRead = let
  val vfs = buf_make(EMBED_SOURCE_PATH_BYTES)
  val () = fs_vfs_buf(path, vfs, isub(EMBED_SOURCE_PATH_BYTES, 1))
  val vp = buf_cstr(vfs)
  val source = (if igt(c_strlen(vp), 0) andalso ieq(fs_exists(vp), 1) andalso igt(fs_size(vp), 0) then vp else path): string
  val r = (case+ text_file_read_max(source, INGRESS_NOTE_MAX_BYTES) of
    | ~TextFile(b) => (case+ doc_note_admit(b) of
      | ~NoteAdmitted(note) => NoteRead(note)
      | ~NoteInvalidUtf8() => NoteRejected(IngressBadUtf8()))
    | ~TextFileError(code) => if ine(fs_exists(source), 1) then NoteMissing()
        else if ieq(code, ~2) then NoteRejected(IngressTooLarge()) else NoteRejected(IngressIoFailed())): NoteRead
  val () = buf_free(vfs)
in r end

implement embedded_doc_load(d, path, level) = let
  val () = doc_set_embed_level(d, level)
in
  doc_load_read(d, path, embedded_note(path))
end

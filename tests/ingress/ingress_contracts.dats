(* Contracts of the ingress door (src/ingress/ingress.sats), phase 1: files and notes.

   argv[1] is an empty scratch directory. The harness opens its own capability (tests
   may, src/main.dats is the only opener in the program) and checks:
   - a missing file is FileMissing / NoteMissing / StatMissing, never a rejection;
   - a valid file arrives whole, as a NoteText for a note, and a document built from it
     holds exactly its bytes;
   - a note that is not valid UTF-8 is NoteRejected(IngressBadUtf8): it is not opened,
     doc_load refuses it too, and the file on disk keeps its bytes;
   - a file above the limit is IngressTooLarge;
   - the directory listing, rename and unlink effects, and no Buf is leaked. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "ingress/ingress.sats"

fun path_in(dir: string, name: string): Buf = let
  var b = buf_make(256)
  val () = buf_push_cstr_range(b, dir, 0, c_strlen(dir))
  val () = buf_push(b, 47)
  val () = buf_push_cstr_range(b, name, 0, c_strlen(name))
  val () = buf_terminate(b)
in b end

fun bytes_of(s: string): Buf = let
  var b = buf_make(64)
  val () = buf_push_cstr_range(b, s, 0, c_strlen(s))
in b end

(* An invalid UTF-8 note: a lone continuation byte and a truncated two-byte lead. *)
fun invalid_bytes(): Buf = let
  var b = buf_make(8)
  val () = buf_push(b, 97) val () = buf_push(b, 128) val () = buf_push(b, 98)
  val () = buf_push(b, 195) val () = buf_push(b, 10)
in b end

fun write_all(pf: !Ingress | path: !Buf, body: Buf): bool = let
  val ok = ingress_write_file(pf | buf_cstr(path), body, buf_len(body))
  val () = buf_free(body)
in ok end

fun missing_cases(pf: !Ingress | dir: string): Nat = let
  val path = path_in(dir, "yok.md")
  val file = (case+ ingress_read_file(pf | buf_cstr(path), 1024) of
    | ~FileMissing() => 0 | ~FileBytes(b) => let val () = buf_free(b) in 1 end
    | ~FileRejected(e) => 1): Nat
  val note = (case+ ingress_read_note(pf | buf_cstr(path)) of
    | ~NoteMissing() => 0 | ~NoteRead(t) => let val () = doc_note_free(t) in 1 end
    | ~NoteRejected(e) => 1): Nat
  val stat = (case+ ingress_stat(pf | buf_cstr(path)) of
    | ~StatMissing() => 0 | ~Stat(kind, size) => 1 | ~StatRejected(e) => 1): Nat
  val exists = test_miss(not(ingress_exists(pf | buf_cstr(path))))
  val () = buf_free(path)
  val () = println!("event=ingress_contract case=missing errors=", file + note + stat + exists)
in file + note + stat + exists end

fun same_text(b: !Buf, s: string): bool =
  ieq(buf_len(b), c_strlen(s)) andalso buf_has_str_at(b, 0, s, false)

fun valid_cases(pf: !Ingress | dir: string): Nat = let
  val text = "# Başlık\nçalışma notu\n"
  val path = path_in(dir, "gecerli.md")
  val wrote = test_miss(write_all(pf | path, bytes_of(text)))
  val file = (case+ ingress_read_file(pf | buf_cstr(path), 1024) of
    | ~FileBytes(b) => let val ok = same_text(b, text) val () = buf_free(b) in test_miss(ok) end
    | ~FileMissing() => 1 | ~FileRejected(e) => 1): Nat
  val stat = (case+ ingress_stat(pf | buf_cstr(path)) of
    | ~Stat(kind, size) => test_miss(ieq(size, c_strlen(text)) andalso (case+ kind of KindFile() => true | KindDir() => false))
    | ~StatMissing() => 1 | ~StatRejected(e) => 1): Nat
  var d: Doc = doc_open()
  val note = (case+ ingress_read_note(pf | buf_cstr(path)) of
    | ~NoteRead(t) => let val () = doc_load_note(d, buf_cstr(path), t) in test_miss(ieq(doc_text_len(d), c_strlen(text))) end
    | ~NoteMissing() => 1 | ~NoteRejected(e) => 1): Nat
  val () = doc_free(d)
  val large = (case+ ingress_read_file(pf | buf_cstr(path), 4) of
    | ~FileRejected(e) => (case+ e of IngressTooLarge() => 0 | IngressIoFailed() => 1 | IngressMissing() => 1
        | IngressBadUtf8() => 1 | IngressOutOfRange() => 1 | IngressMalformed() => 1)
    | ~FileBytes(b) => let val () = buf_free(b) in 1 end | ~FileMissing() => 1): Nat
  val () = buf_free(path)
  val errors = wrote + file + stat + note + large
  val () = println!("event=ingress_contract case=valid errors=", errors)
in errors end

fun invalid_cases(pf: !Ingress | dir: string): Nat = let
  val path = path_in(dir, "bozuk.md")
  val wrote = test_miss(write_all(pf | path, invalid_bytes()))
  val note = (case+ ingress_read_note(pf | buf_cstr(path)) of
    | ~NoteRejected(e) => (case+ e of IngressBadUtf8() => 0 | IngressIoFailed() => 1 | IngressMissing() => 1
        | IngressTooLarge() => 1 | IngressOutOfRange() => 1 | IngressMalformed() => 1)
    | ~NoteRead(t) => let val () = doc_note_free(t) in 1 end | ~NoteMissing() => 1): Nat
  (* the core reader refuses the same note: the document stays empty *)
  var d: Doc = doc_open()
  val loaded = doc_load(d, buf_cstr(path))
  val core = test_miss(not(loaded) andalso ieq(doc_text_len(d), 0))
  val () = doc_free(d)
  (* nothing was written back: the five bytes are on disk as they were *)
  val kept = (case+ ingress_read_file(pf | buf_cstr(path), 1024) of
    | ~FileBytes(b) => let
        val ok = ieq(buf_len(b), 5) andalso buf_byte_is(b, 1, 128) andalso buf_byte_is(b, 3, 195)
        val () = buf_free(b) in test_miss(ok) end
    | ~FileMissing() => 1 | ~FileRejected(e) => 1): Nat
  val () = buf_free(path)
  val errors = wrote + note + core + kept
  val () = println!("event=ingress_contract case=invalid_utf8 errors=", errors)
in errors end

fun count_entries{k:nat} .<k>. (pf: !Ingress | left: int(k), d: !IngressDir, files: int, subs: int): @(int, int) =
  if left = 0 then @(files, subs) else let
    var name = buf_make(0)
    val entry = ingress_dir_next(pf | d, name)
    val dot = buf_byte_is(name, 0, 46)
    val () = buf_free(name)
  in case+ entry of
    | DirEnd() => @(files, subs)
    | DirFile() => count_entries(pf | left - 1, d, (if dot then files else iadd(files, 1)), subs)
    | DirSub() => count_entries(pf | left - 1, d, files, (if dot then subs else iadd(subs, 1)))
  end

fun effect_cases(pf: !Ingress | dir: string): Nat = let
  val sub = path_in(dir, "alt")
  val made = test_miss(ingress_mkdir(pf | buf_cstr(sub)) andalso ingress_is_dir(pf | buf_cstr(sub)))
  val listed = (case+ ingress_dir_open(pf | dir) of
    | ~None_vt() => 1
    | ~Some_vt(d) => let
        val @(files, subs) = count_entries(pf | 64, d, 0, 0)
        val () = ingress_dir_close(pf | d)
      in test_miss(ieq(files, 2) andalso ieq(subs, 1)) end): Nat
  val src = path_in(dir, "gecerli.md")
  val dst = path_in(dir, "alt/tasindi.md")
  val moved = test_miss(ingress_rename(pf | buf_cstr(src), buf_cstr(dst))
    andalso not(ingress_exists(pf | buf_cstr(src))) andalso ingress_exists(pf | buf_cstr(dst)))
  val bad = path_in(dir, "bozuk.md")
  val removed = test_miss(ingress_unlink(pf | buf_cstr(dst)) andalso ingress_unlink(pf | buf_cstr(bad))
    andalso ingress_rmdir(pf | buf_cstr(sub)))
  val () = buf_free(sub) val () = buf_free(src) val () = buf_free(dst) val () = buf_free(bad)
  val errors = made + listed + moved + removed
  val () = println!("event=ingress_contract case=effects errors=", errors)
in errors end

implement main0() = let
  val (pf | ()) = ingress_open()
  val before = mem_live()
  val errors = (if ine(c_argc(), 2) then 1 else let val dir = c_argv(1) in
    missing_cases(pf | dir) + valid_cases(pf | dir) + invalid_cases(pf | dir) + effect_cases(pf | dir) end): Nat
  val leaks = test_miss(ieq(before, mem_live()))
  prval () = ingress_close(pf)
  val () = println!("event=ingress_contracts errors=", errors, " buf_errors=", leaks)
in if igt(errors + leaks, 0) then exit(1) else () end

(* Contracts of the ingress door (src/ingress/ingress.sats), phase 1: files and notes;
   phase 2: the decoders behind ingress_next_event, on raw X11 event fields.

   argv[1] is an empty scratch directory. The harness opens its own capability (tests
   may, src/main.dats is the only opener in the program) and checks:
   - a missing file is FileMissing / NoteMissing / StatMissing, never a rejection;
   - a valid file arrives whole, as a NoteText for a note, and a document built from it
     holds exactly its bytes;
   - a note that is not valid UTF-8 is NoteRejected(IngressBadUtf8): it is not opened,
     doc_load refuses it too, and the file on disk keeps its bytes;
   - a file above the limit is IngressTooLarge;
   - the directory listing, rename and unlink effects, and no Buf is leaked;
   - events: a zero or negative resize, an unknown button, wheel step or key code is
     EvRejected (and logged); buttons, wheel, motion and modifiers decode to their typed
     fields; typed text is filtered once (a text with an escape byte is dropped and
     logged, the Escape key's own ESC is not text and not logged). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "ingress/ingress.sats"
staload "core_platform/input.sats"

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

(* ---- Events (phase 2) ---------------------------------------------------- *)

(* X11 modifier masks (the protocol's fixed values): ShiftMask, ControlMask, Mod1Mask. *)
#define X_SHIFT 1
#define X_CTRL 4
#define X_ALT 8

fun mods_bits(m: Mods): int = let
  val c: int = if m.ctrl then 1 else 0
  val a: int = if m.alt then 2 else 0
  val s: int = if m.shift then 4 else 0
in iadd(iadd(c, a), s) end

fun btn_num(b: Btn): int = case+ b of
  | BtnLeft() => 1 | BtnMiddle() => 2 | BtnRight() => 3 | BtnWheelUp() => 4 | BtnWheelDown() => 5

fun press_num(p: Press): int = case+ p of | Pressed() => 1 | Released() => 0

fun first_byte{n:nat}(b: !BufN(n)): int = let
  val len = bufn_len(b)
in if len > 0 then bufn_get(b, 0) else ~1 end

(* What a decoded event holds: its constructor and up to five of its fields. *)
typedef Seen = @(int, int, int, int, int, int)

fun seen_of(ev: !Event): Seen = case+ ev of
  | EvNone() => @(0, 0, 0, 0, 0, 0)
  | EvClose() => @(1, 0, 0, 0, 0, 0)
  | EvExpose() => @(2, 0, 0, 0, 0, 0)
  | EvResize(w, h) => @(3, w, h, 0, 0, 0)
  | EvKey(k) => @(4, key_press_key(k), key_press_char(k), mods_bits(key_press_mods(k)), 0, ~1)
  | EvText(k, t) => @(5, key_press_key(k), key_press_char(k), mods_bits(key_press_mods(k)), bufn_len(t), first_byte(t))
  | EvButton(p, b) => @(6, press_num(p), btn_num(b.btn), b.x, b.y, mods_bits(b.mods))
  | EvMotion(m) => @(7, 0, 0, m.x, m.y, mods_bits(m.mods))
  | EvWheel(b) => @(8, 0, btn_num(b.btn), b.x, b.y, mods_bits(b.mods))
  | EvSelRequest(_) => @(9, 0, 0, 0, 0, 0)
  | EvPaste(b) => @(10, bufn_len(b), 0, 0, 0, 0)
  | EvSelLost() => @(11, 0, 0, 0, 0, 0)
  | EvSignalExit() => @(12, 0, 0, 0, 0, 0)
  | EvRejected(e) => @(13, (case+ e of
      | IngressOutOfRange() => 1 | IngressMalformed() => 2 | IngressTooLarge() => 3
      | IngressIoFailed() => 4 | IngressMissing() => 5 | IngressBadUtf8() => 6), 0, 0, 0, 0)

fun seen(ev: Event): Seen = let
  val r = seen_of(ev)
  val () = ingress_event_free(ev)
in r end

fun is_seen(ev: Event, t: int, a: int, b: int, c: int, d: int, e: int): Nat = let
  val r = seen(ev)
in test_miss(ieq(r.0, t) andalso ieq(r.1, a) andalso ieq(r.2, b) andalso ieq(r.3, c) andalso ieq(r.4, d) andalso ieq(r.5, e)) end

fun text_of(s: string): Buf = let
  var b = buf_make(64)
  val () = buf_push_cstr_range(b, s, 0, c_strlen(s))
in b end

fun esc_text(): Buf = let
  var b = buf_make(64)
  val () = buf_push(b, 27)
in b end

fun mixed_esc_text(): Buf = let
  var b = buf_make(64)
  val () = buf_push(b, 97) val () = buf_push(b, 27) val () = buf_push(b, 98)
in b end

fun bytes2(a: int, b: int): Buf = let
  var t = buf_make(64)
  val () = buf_push(t, a) val () = buf_push(t, b)
in t end

fun filter_text_case(): Buf = let
  var t = buf_make(64)
  val () = buf_push(t, 97) val () = buf_push(t, 9) val () = buf_push(t, 98)
  val () = buf_push(t, 1) val () = buf_push(t, 99)
in t end

fun ctrl_a_text(): Buf = let
  var b = buf_make(64)
  val () = buf_push(b, 1)
in b end

fun resize_cases(): Nat = let
  val zero = is_seen(ingress_resize_of(0, 0), 13, 1, 0, 0, 0, 0)
  val flat = is_seen(ingress_resize_of(640, 0), 13, 1, 0, 0, 0, 0)
  val negative = is_seen(ingress_resize_of(~5, 480), 13, 1, 0, 0, 0, 0)
  val good = is_seen(ingress_resize_of(800, 600), 3, 800, 600, 0, 0, 0)
  val errors = zero + flat + negative + good
  val () = println!("event=ingress_contract case=resize errors=", errors)
in errors end

fun pointer_cases(): Nat = let
  val m0 = ingress_mods_of(0)
  val m1 = ingress_mods_of(X_CTRL + X_SHIFT + X_ALT)
  val mods = test_miss(ieq(mods_bits(m0), 0) andalso ieq(mods_bits(m1), 7)
    andalso ieq(mods_bits(ingress_mods_of(X_CTRL)), 1) andalso ieq(mods_bits(ingress_mods_of(X_SHIFT)), 4))
  val down = is_seen(ingress_pointer_of(KindDown(), 1, 10, 20, X_CTRL + X_SHIFT), 6, 1, 1, 10, 20, 5)
  val up = is_seen(ingress_pointer_of(KindUp(), 3, ~4, 7, 0), 6, 0, 3, ~4, 7, 0)
  val middle = is_seen(ingress_pointer_of(KindDown(), 2, 0, 0, X_ALT), 6, 1, 2, 0, 0, 2)
  val bad_button = is_seen(ingress_pointer_of(KindDown(), 7, 0, 0, 0), 13, 1, 0, 0, 0, 0)
  val wheel_up = is_seen(ingress_pointer_of(KindWheel(), 4, 5, 6, X_CTRL), 8, 0, 4, 5, 6, 1)
  val wheel_down = is_seen(ingress_pointer_of(KindWheel(), 5, 5, 6, 0), 8, 0, 5, 5, 6, 0)
  val bad_wheel = is_seen(ingress_pointer_of(KindWheel(), 6, 0, 0, 0), 13, 1, 0, 0, 0, 0)
  val motion = is_seen(ingress_pointer_of(KindMotion(), 0, 300, 200, X_SHIFT), 7, 0, 0, 300, 200, 4)
  val not_pointer = is_seen(ingress_pointer_of(KindKey(), 1, 0, 0, 0), 13, 2, 0, 0, 0, 0)
  val errors = mods + down + up + middle + bad_button + wheel_up + wheel_down + bad_wheel + motion + not_pointer
  val () = println!("event=ingress_contract case=pointer errors=", errors)
in errors end

fun key_cases(): Nat = let
  val typed = is_seen(ingress_key_of(97, 97, X_SHIFT, text_of("A"), 1), 5, 97, 97, 4, 1, 65)
  val escape = is_seen(ingress_key_of(267, 0, 0, esc_text(), 1), 4, 267, 0, 0, 0, ~1)
  val ctrl_a = is_seen(ingress_key_of(97, 97, X_CTRL, ctrl_a_text(), 1), 4, 97, 97, 1, 0, ~1)
  val tab = is_seen(ingress_key_of(266, 0, 0, bytes2(9, 0), 1), 5, 266, 0, 0, 1, 9)
  val utf8 = is_seen(ingress_key_of(0, 0, 0, bytes2(197, 159), 2), 5, 0, 0, 0, 2, 197)
  val mixed = is_seen(ingress_key_of(97, 97, 0, mixed_esc_text(), 3), 4, 97, 97, 0, 0, ~1)
  val beyond = is_seen(ingress_key_of(97, 97, 0, text_of("a"), 1000), 4, 97, 97, 0, 0, ~1)
  val big_code = is_seen(ingress_key_of(284, 0, 0, text_of(""), 0), 13, 1, 0, 0, 0, 0)
  val neg_code = is_seen(ingress_key_of(~1, 0, 0, text_of(""), 0), 13, 1, 0, 0, 0, 0)
  val big_char = is_seen(ingress_key_of(97, 123, 0, text_of("a"), 1), 13, 1, 0, 0, 0, 0)
  val f12 = is_seen(ingress_key_of(283, 0, 0, text_of(""), 0), 4, 283, 0, 0, 0, ~1)
  val errors = typed + escape + ctrl_a + tab + utf8 + mixed + beyond + big_code + neg_code + big_char + f12
  val () = println!("event=ingress_contract case=key errors=", errors)
in errors end

fun filter_cases(): Nat = let
  var b = filter_text_case()
  val n = ingress_filter_text(b, 5)
  val kept = test_miss(ieq(n, 4))
  val () = buf_free(b)
  val () = println!("event=ingress_contract case=filter errors=", kept)
in kept end

fun event_cases(): Nat = resize_cases() + pointer_cases() + key_cases() + filter_cases()

implement main0() = let
  val (pf | ()) = ingress_open()
  val before = mem_live()
  val errors = (if ine(c_argc(), 2) then 1 else let val dir = c_argv(1) in
    missing_cases(pf | dir) + valid_cases(pf | dir) + invalid_cases(pf | dir) + effect_cases(pf | dir)
      + event_cases() end): Nat
  val leaks = test_miss(ieq(before, mem_live()))
  prval () = ingress_close(pf)
  val () = println!("event=ingress_contracts errors=", errors, " buf_errors=", leaks)
in if igt(errors + leaks, 0) then exit(1) else () end

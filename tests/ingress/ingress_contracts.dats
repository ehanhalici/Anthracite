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
     logged, the Escape key's own ESC is not text and not logged);
   - configuration (phase 3): a valid session.json keeps every value, each invalid field
     is rejected once (logged) and takes its named fallback session_fallback_<field>, a
     missing session.json is session_missing(), a bad keybinding is skipped (logged);
   - process (phase 4): the command line parses once into a RunMode (a session with or
     without a vault argument, the self test, a fold dump); an environment variable reads as
     EnvSet / EnvEmpty / EnvUnset; a switch or path variable that is set but unusable is
     rejected (logged once) and takes its named fallback, an unset one its default without a
     log; the clock never runs backwards; the instance lock is held once (a second take is
     busy and names the owner's pid) and is unavailable without a lock file. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
#include "./../support/test_bytes.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "core_runtime/work_publish.sats"
#include "support/test_doc_load.hats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "win/input.sats"
staload "flag.sats"
staload "ui_workspace/common/ui_common.sats"
staload "config/conf.sats"
staload "core_runtime/config_io.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "foundation/instant.sats"
#if defined(ANTHRACITE_OS_WIN)
#then
staload "os_win/set_environment_airlock.sats"
#else
staload "os_posix/set_environment_airlock.sats"

#endif
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "airlock.sats"
#include "support/test_events.hats"

fun path_in(dir: string, name: string): Buf = let
    var b = buf_make(256)
    val () = buf_push_cstr(b, dir)
    val () = buf_push(b, 47)
    val () = buf_push_cstr(b, name)
    val () = buf_terminate(b)
in
    b
end

fun bytes_of(s: string): Buf = let
    var b = buf_make(64)
    val () = buf_push_cstr(b, s)
in
    b
end

(* An invalid UTF-8 note: a lone continuation byte and a truncated two-byte lead. *)
fun invalid_bytes(): Buf = let
    var b = buf_make(8)
    val () = buf_push(b, 97)
    val () = buf_push(b, 128)
    val () = buf_push(b, 98)
    val () = buf_push(b, 195)
    val () = buf_push(b, 10)
in
    b
end

fun write_all(pf: !Ingress | path: !Buf, body: Buf): bool = let
    val ok = ingress_told("selftest", ingress_write_file(pf | buf_cstr(path), body))
    val () = buf_free(body)
in
    ok
end

fun missing_cases(pf: !Ingress | dir: string): Nat = let
    val path = path_in(dir, "yok.md")
    val file = (
        case+ ingress_read_file(pf | buf_cstr(path), 1024) of
        | ~FileMissing() => 0
        | ~FileBytes(b) => let
                val () = buf_free(b)
            in
                1
            end
        | ~FileRejected(e) => 1
    ): Nat
    val note = (
        case+ ingress_read_note(pf | buf_cstr(path)) of
        | ~NoteMissing() => 0
        | ~NoteRead(t) => let
                val () = doc_note_free(t)
            in
                1
            end
        | ~NoteRejected(e) => 1
    ): Nat
    val stat = (
        case+ ingress_stat(pf | buf_cstr(path)) of
        | ~StatMissing() => 0
        | ~StatDir() => 1
        | ~StatFile(size) => 1
        | ~StatFileUnsized(e) => 1
    ): Nat
    val exists = test_miss(not(ingress_exists(pf | buf_cstr(path))))
    val () = buf_free(path)
    val () = println!("event=ingress_contract case=missing errors=", file + note + stat + exists)
in
    file + note + stat + exists
end

fun same_text(b: !Buf, s: string): bool =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => ieq(buf_len(b), n) andalso buf_has_str_at(b, 0, s)
    | ~StrlenTooLong() => false

fun same_size(size: int, s: string): bool =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => ieq(size, n)
    | ~StrlenTooLong() => false

fun valid_cases(pf: !Ingress | dir: string): Nat = let
    val text = "# Başlık\nçalışma notu\n"
    val path = path_in(dir, "gecerli.md")
    val wrote = test_miss(write_all(pf | path, bytes_of(text)))
    val file = (
        case+ ingress_read_file(pf | buf_cstr(path), 1024) of
        | ~FileBytes(b) => let
                val ok = same_text(b, text)
                val () = buf_free(b)
            in
                test_miss(ok)
            end
        | ~FileMissing() => 1
        | ~FileRejected(e) => 1
    ): Nat
    val stat = (
        case+ ingress_stat(pf | buf_cstr(path)) of
        | ~StatFile(size) => test_miss(same_size(size, text))
        | ~StatDir() => 1
        | ~StatMissing() => 1
        | ~StatFileUnsized(e) => 1
    ): Nat
    var d: Doc = doc_open()
    val note = (
        case+ ingress_read_note(pf | buf_cstr(path)) of
        | ~NoteRead(t) => let
                val () = doc_load_note(d, buf_cstr(path), t)
            in
                test_miss(same_size(doc_text_len(d), text))
            end
        | ~NoteMissing() => 1
        | ~NoteRejected(e) => 1
    ): Nat
    val () = pending_work_publish(doc_free(d))
    val large = (
        case+ ingress_read_file(pf | buf_cstr(path), 4) of
        | ~FileRejected(e) => (
                case+ e of
                  IngressTooLarge() => 0
                | IngressIoFailed() => 1
                | IngressMissing() => 1
                | IngressBadUtf8() => 1
                | IngressOutOfRange() => 1
                | IngressMalformed() => 1
            )
        | ~FileBytes(b) => let
                val () = buf_free(b)
            in
                1
            end
        | ~FileMissing() => 1
    ): Nat
    val () = buf_free(path)
    val errors = wrote + file + stat + note + large
    val () = println!("event=ingress_contract case=valid errors=", errors)
in
    errors
end

fun invalid_cases(pf: !Ingress | dir: string): Nat = let
    val path = path_in(dir, "bozuk.md")
    val wrote = test_miss(write_all(pf | path, invalid_bytes()))
    val note = (
        case+ ingress_read_note(pf | buf_cstr(path)) of
        | ~NoteRejected(e) => (
                case+ e of
                  IngressBadUtf8() => 0
                | IngressIoFailed() => 1
                | IngressMissing() => 1
                | IngressTooLarge() => 1
                | IngressOutOfRange() => 1
                | IngressMalformed() => 1
            )
        | ~NoteRead(t) => let
                val () = doc_note_free(t)
            in
                1
            end
        | ~NoteMissing() => 1
    ): Nat
    (* the core reader refuses the same note: the document stays empty *)
    var d: Doc = doc_open()
    val loaded = doc_load(d, buf_cstr(path))
    val core = test_miss(not(loaded) andalso ieq(doc_text_len(d), 0))
    val () = pending_work_publish(doc_free(d))
    (* nothing was written back: the five bytes are on disk as they were *)
    val kept = (
        case+ ingress_read_file(pf | buf_cstr(path), 1024) of
        | ~FileBytes(b) => let
                val ok =
                    ieq(buf_len(b), 5) andalso buf_byte_is(b, 1, 128) andalso buf_byte_is(b, 3, 195)
                val () = buf_free(b)
            in
                test_miss(ok)
            end
        | ~FileMissing() => 1
        | ~FileRejected(e) => 1
    ): Nat
    val () = buf_free(path)
    val errors = wrote + note + core + kept
    val () = println!("event=ingress_contract case=invalid_utf8 errors=", errors)
in
    errors
end

(* The sparse note "<dir>-large/<name>" (made by run_ingress_contracts.cmake) is refused for the
   reason, before any of it is read. *)
fun large_note_refused(pf: !Ingress | dir: string, name: string, reason: string): Nat = let
    var path = buf_make(64)
    val () = buf_push_cstr(path, dir)
    val () = buf_push_cstr(path, "-large/")
    val () = buf_push_cstr(path, name)
    val before = mem_live()
    val refused = (
        case+ ingress_read_note(pf | buf_cstr(path)) of
        | ~NoteRejected(e) => (ingress_error_name(e) = reason)
        | ~NoteRead(t) => (doc_note_free(t); false)
        | ~NoteMissing() => false
    ): bool
    val unread = ieq(before, mem_live())
    val () = buf_free(path)
in
    test_miss(refused andalso unread)
end

(* One byte past the note limit; one past the largest text (2^30 - 1); one past an int. *)
fun large_note_cases(pf: !Ingress | dir: string): Nat = let
    val note = large_note_refused(pf | dir, "50000001.md", "too_large")
    val text = large_note_refused(pf | dir, "1073741824.md", "too_large")
    val word = large_note_refused(pf | dir, "2147483648.md", "io_failed")
    val errors = note + text + word
    val () = println!("event=ingress_contract case=large_notes errors=", errors)
in
    errors
end

fun count_entries{k:nat} .<k>. (
    pf: !Ingress | left: int(k),
    d: !IngressDir,
    files: int,
    subs: int
): @(int, int) =
    if left = 0 then
        @(files, subs)
    else let
        var name = buf_make(0)
        val entry = ingress_dir_next(pf | d, name)
        val dot = buf_byte_is(name, 0, 46)
        val () = buf_free(name)
    in
        case+ entry of
        | ~DirEnd() => @(files, subs)
        (* no entry a listing gives: neither count is then what the caller expects *)
        | ~DirFailed(_) => @(~1, ~1)
        | ~DirFile() => count_entries(pf | left - 1, d, (if dot then files else (files + 1)), subs)
        | ~DirSub() => count_entries(pf | left - 1, d, files, (if dot then subs else (subs + 1)))
    end

fun effect_cases(pf: !Ingress | dir: string): Nat = let
    val sub = path_in(dir, "alt")
    val made = test_miss(ingress_told("selftest", ingress_mkdir(pf | buf_cstr(sub)))
        andalso ingress_is_dir(pf | buf_cstr(sub)))
    val listed = (
        case+ ingress_dir_open(pf | dir) of
        | ~IngressDirAbsent() => 1
        | ~IngressDirRefused(_) => 1
        | ~IngressDirOpened(d) => let
                val @(files, subs) = count_entries(pf | 64, d, 0, 0)
                val () = ingress_dir_close(pf | d)
            in
                test_miss(ieq(files, 2) andalso ieq(subs, 1))
            end
    ): Nat
    val src = path_in(dir, "gecerli.md")
    val dst = path_in(dir, "alt/tasindi.md")
    val moved = test_miss(ingress_told(
        "selftest",
        ingress_rename(pf | buf_cstr(src), buf_cstr(dst))
    )
        andalso not(ingress_exists(pf | buf_cstr(src)))
        andalso ingress_exists(pf | buf_cstr(dst)))
    val bad = path_in(dir, "bozuk.md")
    val removed = test_miss(ingress_told("selftest", ingress_unlink(pf | buf_cstr(dst)))
        andalso ingress_told("selftest", ingress_unlink(pf | buf_cstr(bad)))
        andalso ingress_told("selftest", ingress_rmdir(pf | buf_cstr(sub))))
    val () = buf_free(sub)
    val () = buf_free(src)
    val () = buf_free(dst)
    val () = buf_free(bad)
    val errors = made + listed + moved + removed
    val () = println!("event=ingress_contract case=effects errors=", errors)
in
    errors
end

(* ---- Events (phase 2) ---------------------------------------------------- *)

(* X11 modifier masks (the protocol's fixed values): ShiftMask, ControlMask, Mod1Mask. *)
#define X_SHIFT 1
#define X_CTRL 4
#define X_ALT 8

fun mods_bits(m: Mods): int = let
    val c = (if m.ctrl then 1 else 0): int
    val a = (if m.alt then 2 else 0): int
    val s = (if m.shift then 4 else 0): int
in
    ((c + a) + s)
end

fun btn_num(b: Btn): int =
    case+ b of
    | BtnLeft() => 1
    | BtnMiddle() => 2
    | BtnRight() => 3
    | BtnWheelUp() => 4
    | BtnWheelDown() => 5

fun press_num(p: Press): int =
    case+ p of
    | Pressed() => 1
    | Released() => 0

fun first_byte{n:nat}(b: !BufN(n)): int = let
    val len = bufn_len(b)
in
    if len > 0 then bufn_get(b, 0) else ~1
end

(* What a decoded event holds: its constructor and up to five of its fields. *)
typedef Seen = @(int, int, int, int, int, int)

fun seen_of(ev: !Event): Seen =
    case+ ev of
    | EvNone() => @(0, 0, 0, 0, 0, 0)
    | EvClose() => @(1, 0, 0, 0, 0, 0)
    | EvExpose() => @(2, 0, 0, 0, 0, 0)
    | EvResize(w, h) => @(3, w, h, 0, 0, 0)
    | EvKey(k) => @(4, key_press_key(k), key_press_char(k), mods_bits(key_press_mods(k)), 0, ~1)
    | EvText(k, t) => @(
            5,
            key_press_key(k),
            key_press_char(k),
            mods_bits(key_press_mods(k)),
            bufn_len(t),
            first_byte(t)
        )
    | EvButton(p, b) => @(6, press_num(p), btn_num(b.btn), b.x, b.y, mods_bits(b.mods))
    | EvMotion(m) => @(7, 0, 0, m.x, m.y, mods_bits(m.mods))
    | EvWheel(b) => @(8, 0, btn_num(b.btn), b.x, b.y, mods_bits(b.mods))
    | EvSelRequest(_) => @(9, 0, 0, 0, 0, 0)
    | EvPaste(b) => @(10, bufn_len(b), 0, 0, 0, 0)
    | EvSelLost() => @(11, 0, 0, 0, 0, 0)
    | EvSignalExit() => @(12, 0, 0, 0, 0, 0)
    | EvSystem(_) => @(14, 0, 0, 0, 0, 0)
    | EvRejected(e) => @(
            13,
            (
                case+ e of
                | IngressOutOfRange() => 1
                | IngressMalformed() => 2
                | IngressTooLarge() => 3
                | IngressIoFailed() => 4
                | IngressMissing() => 5
                | IngressBadUtf8() => 6
            ),
            0,
            0,
            0,
            0
        )

fun seen(ev: Event): Seen = let
    val r = seen_of(ev)
    val () = ingress_event_free(ev)
in
    r
end

fun is_seen(ev: Event, t: int, a: int, b: int, c: int, d: int, e: int): Nat = let
    val r = seen(ev)
in
    test_miss(ieq(r.0, t)
        andalso ieq(r.1, a)
        andalso ieq(r.2, b)
        andalso ieq(r.3, c)
        andalso ieq(r.4, d)
        andalso ieq(r.5, e))
end

fun text_of(s: string): Buf = let
    var b = buf_make(64)
    val () = buf_push_cstr(b, s)
in
    b
end

fun esc_text(): Buf = let
    var b = buf_make(64)
    val () = buf_push(b, 27)
in
    b
end

fun mixed_esc_text(): Buf = let
    var b = buf_make(64)
    val () = buf_push(b, 97)
    val () = buf_push(b, 27)
    val () = buf_push(b, 98)
in
    b
end

fun bytes2(a: int, b: int): Buf = let
    var t = buf_make(64)
    val () = buf_push(t, test_byte(a))
    val () = buf_push(t, test_byte(b))
in
    t
end

fun filter_text_case(): Buf = let
    var t = buf_make(64)
    val () = buf_push(t, 97)
    val () = buf_push(t, 9)
    val () = buf_push(t, 98)
    val () = buf_push(t, 1)
    val () = buf_push(t, 99)
in
    t
end

fun ctrl_a_text(): Buf = let
    var b = buf_make(64)
    val () = buf_push(b, 1)
in
    b
end

fun resize_cases(): Nat = let
    val zero = is_seen(resize_of_words(0, 0), 13, 1, 0, 0, 0, 0)
    val flat = is_seen(resize_of_words(640, 0), 13, 1, 0, 0, 0, 0)
    val negative = is_seen(resize_of_words(~5, 480), 13, 1, 0, 0, 0, 0)
    val good = is_seen(resize_of_words(800, 600), 3, 800, 600, 0, 0, 0)
    val errors = zero + flat + negative + good
    val () = println!("event=ingress_contract case=resize errors=", errors)
in
    errors
end

fun pointer_cases(): Nat = let
    val m0 = mods_of_word(0)
    val m1 = mods_of_word(X_CTRL + X_SHIFT + X_ALT)
    val mods = test_miss(ieq(mods_bits(m0), 0)
        andalso ieq(mods_bits(m1), 7)
        andalso ieq(mods_bits(mods_of_word(X_CTRL)), 1)
        andalso ieq(mods_bits(mods_of_word(X_SHIFT)), 4))
    val down =
        is_seen(pointer_of_words(KindDown(), 1, 10, 20, X_CTRL + X_SHIFT), 6, 1, 1, 10, 20, 5)
    val up = is_seen(pointer_of_words(KindUp(), 3, ~4, 7, 0), 6, 0, 3, ~4, 7, 0)
    val middle = is_seen(pointer_of_words(KindDown(), 2, 0, 0, X_ALT), 6, 1, 2, 0, 0, 2)
    val bad_button = is_seen(pointer_of_words(KindDown(), 7, 0, 0, 0), 13, 1, 0, 0, 0, 0)
    val wheel_up = is_seen(pointer_of_words(KindWheel(), 4, 5, 6, X_CTRL), 8, 0, 4, 5, 6, 1)
    val wheel_down = is_seen(pointer_of_words(KindWheel(), 5, 5, 6, 0), 8, 0, 5, 5, 6, 0)
    val bad_wheel = is_seen(pointer_of_words(KindWheel(), 6, 0, 0, 0), 13, 1, 0, 0, 0, 0)
    val motion = is_seen(pointer_of_words(KindMotion(), 0, 300, 200, X_SHIFT), 7, 0, 0, 300, 200, 4)
    val not_pointer = is_seen(pointer_of_words(KindKey(), 1, 0, 0, 0), 13, 2, 0, 0, 0, 0)
    val errors =
        mods
            + down
            + up
            + middle
            + bad_button
            + wheel_up
            + wheel_down
            + bad_wheel
            + motion
            + not_pointer
    val () = println!("event=ingress_contract case=pointer errors=", errors)
in
    errors
end

fun key_cases(): Nat = let
    val typed = is_seen(key_of_words(97, 97, X_SHIFT, text_of("A"), 1), 5, 97, 97, 4, 1, 65)
    val escape = is_seen(key_of_words(267, 0, 0, esc_text(), 1), 4, 267, 0, 0, 0, ~1)
    val ctrl_a = is_seen(key_of_words(97, 97, X_CTRL, ctrl_a_text(), 1), 4, 97, 97, 1, 0, ~1)
    val tab = is_seen(key_of_words(266, 0, 0, bytes2(9, 0), 1), 5, 266, 0, 0, 1, 9)
    val utf8 = is_seen(key_of_words(0, 0, 0, bytes2(197, 159), 2), 5, 0, 0, 0, 2, 197)
    val mixed = is_seen(key_of_words(97, 97, 0, mixed_esc_text(), 3), 4, 97, 97, 0, 0, ~1)
    val beyond = is_seen(key_of_words(97, 97, 0, text_of("a"), 1000), 4, 97, 97, 0, 0, ~1)
    val big_code = is_seen(key_of_words(284, 0, 0, text_of(""), 0), 13, 1, 0, 0, 0, 0)
    val neg_code = is_seen(key_of_words(~1, 0, 0, text_of(""), 0), 13, 1, 0, 0, 0, 0)
    val big_char = is_seen(key_of_words(97, 123, 0, text_of("a"), 1), 13, 1, 0, 0, 0, 0)
    val f12 = is_seen(key_of_words(283, 0, 0, text_of(""), 0), 4, 283, 0, 0, 0, ~1)
    val errors =
        typed + escape + ctrl_a + tab + utf8 + mixed + beyond + big_code + neg_code + big_char + f12
    val () = println!("event=ingress_contract case=key errors=", errors)
in
    errors
end

fun filter_cases(): Nat = let
    var b = filter_text_case()
    val n = filter_text_of(b, 5)
    val kept = test_miss(ieq(n, 4))
    val () = buf_free(b)
    val () = println!("event=ingress_contract case=filter errors=", kept)
in
    kept
end

fun event_cases(): Nat = resize_cases() + pointer_cases() + key_cases() + filter_cases()

(* ---- Phase 3: configuration ---------------------------------------------------

   config_parse on the bytes of session.json: a valid session keeps every value; each
   invalid field is recorded once and takes its named fallback (the harness logs the
   record with ingress_reject, as the shell does, and the runner checks the line); a
   missing session.json is session_missing(). *)

fun push_s(b: &Buf >> _, s: string): void = buf_push_cstr(b, s)

(* A session text with two tabs: fp is a whole line before font_px (an earlier version's font_path
   key, which is not read, or nothing), every other argument the raw text of one value. *)
fun session_text(
    fp: string,
    px: string,
    dpx: string,
    vm: string,
    sp: string,
    act: string,
    ra: string,
    so: string,
    sw: string,
    sc: string,
    pn: string
): Buf = let
    var b = buf_make(512)
    val () = push_s(b, "{\n  ")
    val () = push_s(b, fp)
    val () = push_s(b, "\"font_px\": ")
    val () = push_s(b, px)
    val () = push_s(b, ",\n  \"doc_font_px\": ")
    val () = push_s(b, dpx)
    val () = push_s(b, ",\n  \"viewmode\": ")
    val () = push_s(b, vm)
    val () = push_s(b, ",\n  \"split\": ")
    val () = push_s(b, sp)
    val () = push_s(b, ",\n  \"active\": ")
    val () = push_s(b, act)
    val () = push_s(b, ",\n  \"right_active\": ")
    val () = push_s(b, ra)
    val () = push_s(b, ",\n  \"sidebar_open\": ")
    val () = push_s(b, so)
    val () = push_s(b, ",\n  \"sidebar_width\": ")
    val () = push_s(b, sw)
    val () = push_s(
        b,
        ",\n  \"tab_count\": 2,\n  \"tabs\": [\n    {\"path\": \"/v/a.md\", \"scroll\": 7, \"pane\": 0},\n"
    )
    val () = push_s(b, "    {\"path\": \"/v/b.md\", \"scroll\": ")
    val () = push_s(b, sc)
    val () = push_s(b, ", \"pane\": ")
    val () = push_s(b, pn)
    val () = push_s(b, "}\n  ],\n  \"open_dirs\": [\n    \"/v/d\"\n  ]\n}\n")
in
    b
end

macdef FP_LINE = "\"font_path\": \"f.ttf\",\n  "

fun valid_text(): Buf = session_text(FP_LINE, "20", "24", "1", "1", "0", "1", "0", "300", "9", "1")

(* The values of a session, as plain numbers for the checks (index ~1 = none). *)
typedef Sum = @{
    px = int,
    dpx = int,
    vm = int,
    sp = int,
    so = int,
    sw = int,
    act = int,
    ri = int,
    n = int,
    ln = int,
    sc = int,
    pn = int,
    dirs = int
}

fun tabs_len_of{n:nat} .<n>. (ts: !SessionTabs(n), acc: int): int =
    case+ ts of
      STabsNil() => acc
    | STabsCons(p, _, sc, pn, rest) => tabs_len_of(rest, acc + 1)

(* The line, scroll and pane of the second tab (~1 when there is none). *)
fun second_tab{n:nat}(ts: !SessionTabs(n)): @(int, int, int) =
    case+ ts of
    | STabsNil() => @(~1, ~1, ~1)
    | STabsCons(p, _, sc, pn, rest) => (
            case+ rest of
            | STabsNil() => @(~1, ~1, ~1)
            | STabsCons(p2, ln2, sc2, pn2, rest2) => @(
                    ln2,
                    docpx_offset(sc2, 0LL),
                    tab_pane_code(pn2)
                )
        )

fun sum_of(s: !Session): Sum =
    case+ s of
    | SessionOf(px, dpx, vm, sp, so, sw, act, ri, ts, od) => let
            val a = (
                case+ act of
                  Some_vt(i) => i
                | None_vt() => ~1
            ): int
            val r = (
                case+ ri of
                  Some_vt(i) => i
                | None_vt() => ~1
            ): int
            val n = tabs_len_of(ts, 0)
            val @(ln, sc, pn) = second_tab(ts)
        in
            @{
                px = px,
                dpx = dpx,
                vm = (if is_view_read(vm) then 1 else 0),
                sp = (if sp then 1 else 0),
                so = (if so then 1 else 0),
                sw = sw,
                act = a,
                ri = r,
                n = n,
                ln = ln,
                sc = sc,
                pn = pn,
                dirs = buf_len(od)
            }
        end

fun rejects_len{n:nat} .<n>. (r: !ConfRejects(n), acc: int): int =
    case+ r of
      ConfRejectsNil() => acc
    | ConfRejectsCons(k, w, f, rest) => rejects_len(rest, acc + 1)

fun first_kind(r: !ConfRejectList): string =
    case+ r of
      ConfRejectsNil() => ""
    | ConfRejectsCons(k, w, f, rest) => k

(* The session of text, its values and its rejections; the rejections are logged. *)
fun parse_sum(text: Buf, count: &int >> int, kind: &string >> string): Sum = let
    val b = buf_index_open(text)
    var rj: ConfRejectList = ConfRejectsNil()
    val s = config_parse(b, rj)
    val () = bufn_free(b)
    val sum = sum_of(s)
    val () = session_free(s)
    val () = count := rejects_len(rj, 0)
    val () = kind := first_kind(rj)
    val () = config_log_rejects(rj)
in
    sum
end

fun same_sum(a: Sum, b: Sum): bool =
    ieq(a.px, b.px)
        andalso ieq(a.dpx, b.dpx)
        andalso ieq(a.vm, b.vm)
        andalso ieq(a.sp, b.sp)
        andalso ieq(a.so, b.so)
        andalso ieq(a.sw, b.sw)
        andalso ieq(a.act, b.act)
        andalso ieq(a.ri, b.ri)
        andalso ieq(a.n, b.n)
        andalso ieq(a.ln, b.ln)
        andalso ieq(a.sc, b.sc)
        andalso ieq(a.pn, b.pn)
        andalso ieq(a.dirs, b.dirs)

fun valid_sum(): Sum =
    @{
        px = 20,
        dpx = 24,
        vm = 1,
        sp = 1,
        so = 0,
        sw = 300,
        act = 0,
        ri = 1,
        n = 2,
        ln = 0,
        sc = 9,
        pn = 1,
        dirs = 5
    }

fun valid_as(text: Buf, want: Sum): Nat = let
    var count: int = ~1
    var kind: string = ""
    val got = parse_sum(text, count, kind)
in
    test_miss(ieq(count, 0) andalso same_sum(got, want))
end

fun valid_case(text: Buf): Nat = valid_as(text, valid_sum())

fun with_line(v: Sum, ln: int): Sum =
    @{
        px = v.px,
        dpx = v.dpx,
        vm = v.vm,
        sp = v.sp,
        so = v.so,
        sw = v.sw,
        act = v.act,
        ri = v.ri,
        n = v.n,
        ln = ln,
        sc = v.sc,
        pn = v.pn,
        dirs = v.dirs
    }

(* A tab with the line its view starts at; the texts of the other cases have none, as an earlier version wrote them. *)
fun valid_line_case(): Nat = let
    val v = valid_sum()
in
    valid_as(
        session_text("", "20", "24", "1", "1", "0", "1", "0", "300", "9, \"line\": 268435454", "1"),
        with_line(v, 268435454)
    )
end

(* The face is not a setting: a session with an earlier version's font_path key and one without
   any parse the same, with no rejection. *)
fun valid_session_case(): Nat =
    valid_case(valid_text())
        + valid_case(session_text("", "20", "24", "1", "1", "0", "1", "0", "300", "9", "1"))

(* One invalid field: exactly one rejection of that kind, the fallback in its place and
   every other value as in the valid session. *)
fun invalid_case(text: Buf, expect_kind: string, want: Sum): Nat = let
    var count: int = ~1
    var kind: string = ""
    val got = parse_sum(text, count, kind)
in
    test_miss(ieq(count, 1) andalso ieq(c_strcmp(kind, expect_kind), 0) andalso same_sum(got, want))
end

fun with_px(v: Sum, px: int, dpx: int): Sum =
    @{
        px = px,
        dpx = dpx,
        vm = v.vm,
        sp = v.sp,
        so = v.so,
        sw = v.sw,
        act = v.act,
        ri = v.ri,
        n = v.n,
        ln = v.ln,
        sc = v.sc,
        pn = v.pn,
        dirs = v.dirs
    }

fun with_flags(v: Sum, vm: int, sp: int, so: int, sw: int): Sum =
    @{
        px = v.px,
        dpx = v.dpx,
        vm = vm,
        sp = sp,
        so = so,
        sw = sw,
        act = v.act,
        ri = v.ri,
        n = v.n,
        ln = v.ln,
        sc = v.sc,
        pn = v.pn,
        dirs = v.dirs
    }

fun with_tabs(v: Sum, act: int, ri: int, sc: int, pn: int): Sum =
    @{
        px = v.px,
        dpx = v.dpx,
        vm = v.vm,
        sp = v.sp,
        so = v.so,
        sw = v.sw,
        act = act,
        ri = ri,
        n = v.n,
        ln = v.ln,
        sc = sc,
        pn = pn,
        dirs = v.dirs
    }

fun invalid_field_cases(): Nat = let
    val v = valid_sum()
    val e_px = invalid_case(
        session_text(FP_LINE, "500", "24", "1", "1", "0", "1", "0", "300", "9", "1"),
        "config.font_px",
        with_px(v, 18, 24)
    )
    val e_dpx = invalid_case(
        session_text(FP_LINE, "20", "5", "1", "1", "0", "1", "0", "300", "9", "1"),
        "config.doc_font_px",
        with_px(v, 20, 20)
    )
    val e_vm = invalid_case(
        session_text(FP_LINE, "20", "24", "7", "1", "0", "1", "0", "300", "9", "1"),
        "config.viewmode",
        with_flags(v, 0, 1, 0, 300)
    )
    val e_sp = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "2", "0", "1", "0", "300", "9", "1"),
        "config.split",
        with_flags(v, 1, 0, 0, 300)
    )
    val e_so = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "1", "0", "1", "abc", "300", "9", "1"),
        "config.side_open",
        with_flags(v, 1, 1, 1, 300)
    )
    val e_sw = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "1", "0", "1", "0", "40", "9", "1"),
        "config.sidew",
        with_flags(v, 1, 1, 0, 160)
    )
    val e_act = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "1", "9", "1", "0", "300", "9", "1"),
        "config.active",
        with_tabs(v, 1, 1, 9, 1)
    )
    val e_ri = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "1", "0", "-1", "0", "300", "9", "1"),
        "config.righti",
        with_tabs(v, 0, 0, 9, 1)
    )
    val e_sc = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "1", "0", "1", "0", "300", "-5", "1"),
        "config.scroll",
        with_tabs(v, 0, 1, 0, 1)
    )
    val e_ln = invalid_case(
        session_text(
            FP_LINE,
            "20",
            "24",
            "1",
            "1",
            "0",
            "1",
            "0",
            "300",
            "9, \"line\": 268435455",
            "1"
        ),
        "config.line",
        v
    )
    val e_pn = invalid_case(
        session_text(FP_LINE, "20", "24", "1", "1", "0", "1", "0", "300", "9", "4"),
        "config.pane",
        with_tabs(v, 0, 1, 9, 0)
    )
in
    (e_px + e_dpx + e_vm + e_sp) + (e_so + e_sw + e_act + e_ri) + (e_sc + e_ln + e_pn)
end

(* A vault without session.json: the documented session of a new vault. *)
fun missing_session_case(pf: !Ingress | dir: string): Nat = let
    val path = path_in(dir, "no-session.json")
    val missing = (
        case+ config_read(pf | buf_cstr(path)) of
        | ~ConfigLacking(lack) => (
                case+ lack of
                | ConfigNoFile() => true
                | ConfigNoDirectory() => false
                | ConfigEmpty() => false
                | ConfigRefused() => false
            )
        | ~ConfigBytes(b) => let
                val () = buf_free(b)
            in
                false
            end
    ): bool
    val () = buf_free(path)
    val s = config_load_session(pf | "/ingress-contracts/no-such-vault")
    val got = sum_of(s)
    val () = session_free(s)
    val want = @{
        px = 18,
        dpx = 18,
        vm = 0,
        sp = 0,
        so = 1,
        sw = 240,
        act = ~1,
        ri = ~1,
        n = 0,
        ln = ~1,
        sc = ~1,
        pn = ~1,
        dirs = 0
    }: Sum
in
    test_miss(missing andalso same_sum(got, want))
end

(* keybindings.json: a key that names no key and an unknown command are skipped (logged);
   the valid binding after them still applies. *)
fun keybinding_case(): Nat = let
    var b = buf_make(256)
    val () = push_s(
        b,
        "[{\"key\": \"Hyper+Q\", \"command\": \"save\"}, {\"key\": \"Ctrl+Q\", \"command\": \"no_such\"},\n"
    )
    val () = push_s(b, " {\"key\": \"Ctrl+J\", \"command\": \"save\"}]\n")
    val t = buf_index_open(b)
    var km = keymap_empty()
    val () = keymap_load_defaults(km)
    var rj: ConfRejectList = ConfRejectsNil()
    val () = conf_keybindings_apply(t, km, rj)
    val () = bufn_free(t)
    var ca = Off: Toggle;
    var cm: KmMods = 0
    var ck: KmKey = 0
    val c = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, 106 (* j *), On)
    val n = rejects_len(rj, 0)
    val () = config_log_rejects(rj)
    val () = keymap_free(km)
in
    test_miss(ieq(n, 2) andalso is_cmd(c, CMD_SAVE))
end

fun named_cmd(name: string): Cmd = let
    var b = buf_make(32)
    val () = push_s(b, name)
    val n = buf_len(b)
    val cmd = keymap_cmd_by_name(b, 0, n)
    val () = buf_free(b)
in
    cmd
end

(* The commands of codes 1 to n, each by the name it is written with; a command without a name
   (text_input, a code no command has) is read by none. *)
fun command_name_misses{n:nat | n <= CMD_CODE_LAST} .<n>. (n: int(n), misses: Nat): Nat =
    if n = 0 then
        misses
    else let
        val cmd = cmd_of_code(n)
        val name = keymap_cmd_name(cmd)
        val want = if cstr_is_empty(name) then CMD_NONE else cmd
    in
        command_name_misses(n - 1, misses + test_miss(is_cmd(named_cmd(name), want)))
    end

(* Every command is read by its own name, in capitals too; a name that is not exactly one of them
   names no command. *)
fun command_name_cases(): Nat =
    command_name_misses(70, 0)
        + test_miss(is_cmd(named_cmd("Caret_LEFT"), CMD_CARET_LEFT)
            andalso is_cmd(named_cmd(""), CMD_NONE)
            andalso is_cmd(named_cmd("caret_lef"), CMD_NONE)
            andalso is_cmd(named_cmd("caret_leftx"), CMD_NONE)
            andalso is_cmd(named_cmd("text_input"), CMD_NONE))

(* The default keymap: Shift held does not stop Delete / Backspace (a selection made with
   Shift+arrows is deleted while Shift is still down); Ctrl+Up / Down are the paragraph motions,
   named para_up / para_down in keybindings.json. *)
fun keymap_default_cases(): Nat = let
    var km = keymap_empty()
    val () = keymap_load_defaults(km)
    var ca = Off: Toggle;
    var cm: KmMods = 0
    var ck: KmKey = 0
    val del = keymap_resolve(km, ca, cm, ck, KEYMOD_SHIFT, KEYCODE_DELETE, On)
    val back = keymap_resolve(km, ca, cm, ck, KEYMOD_SHIFT, KEYCODE_BACKSPACE, On)
    val pu = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, KEYCODE_UP, On)
    val pd = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL, KEYCODE_DOWN, On)
    val spu = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_UP, On)
    val spd = keymap_resolve(km, ca, cm, ck, KEYMOD_CTRL + KEYMOD_SHIFT, KEYCODE_DOWN, On)
    var nb = buf_make(32)
    val () = push_s(nb, "select_para_down")
    val nlen = buf_len(nb)
    val named = keymap_cmd_by_name(nb, 0, nlen)
    val () = buf_free(nb)
    val () = keymap_free(km)
in
    test_miss(is_cmd(del, CMD_DELETE)
        andalso is_cmd(back, CMD_BACKSPACE)
        andalso is_cmd(pu, CMD_PARA_UP)
        andalso is_cmd(pd, CMD_PARA_DOWN)
        andalso is_cmd(spu, CMD_SELECT_PARA_UP)
        andalso is_cmd(spd, CMD_SELECT_PARA_DOWN)
        andalso is_cmd(named, CMD_SELECT_PARA_DOWN)
        andalso ieq(cmd_code(CMD_SELECT_PARA_DOWN), 70)
        andalso is_cmd(cmd_of_code(67), CMD_PARA_UP))
end

fun config_cases(pf: !Ingress | dir: string): Nat =
    valid_session_case()
        + valid_line_case()
        + invalid_field_cases()
        + missing_session_case(pf | dir)
        + keybinding_case()
        + command_name_cases()
        + keymap_default_cases()

(* ---- Phase 4: arguments, environment, clock, instance lock ---- *)

fun normal_with(m: RunMode, want: string): bool =
    case+ m of
    | ~RunNormal(v) => (
            case+ v of
              ~Some_vt(a) => c_strcmp(a, want) = 0
            | ~None_vt() => false
        )
    | ~RunSelfTest() => false
    | ~RunFoldDump(_) => false

fun normal_without(m: RunMode): bool =
    case+ m of
    | ~RunNormal(v) => (
            case+ v of
              ~Some_vt(_) => false
            | ~None_vt() => true
        )
    | ~RunSelfTest() => false
    | ~RunFoldDump(_) => false

fun self_test(m: RunMode): bool =
    case+ m of
    | ~RunSelfTest() => true
    | ~RunNormal(v) => let
            val () = (
                case+ v of
                  ~Some_vt(_) => ()
                | ~None_vt() => ()
            )
        in
            false
        end
    | ~RunFoldDump(_) => false

fun fold_dump(m: RunMode, want: string): bool =
    case+ m of
    | ~RunFoldDump(path) => c_strcmp(path, want) = 0
    | ~RunNormal(v) => let
            val () = (
                case+ v of
                  ~Some_vt(_) => ()
                | ~None_vt() => ()
            )
        in
            false
        end
    | ~RunSelfTest() => false

(* argv is parsed once: the first argument names the mode, a second one is the fold dump's
   note; --fold-dump without a note is an ordinary (vault) argument, as before. *)
fun args_cases(pf: !Ingress | dir: string): Nat = let
    val none = test_miss(normal_without(ingress_args_of(1, "", "")))
    val vault = test_miss(normal_with(ingress_args_of(2, "/vault", ""), "/vault"))
    val extra = test_miss(normal_with(ingress_args_of(3, "/vault", "more"), "/vault"))
    val st = test_miss(self_test(ingress_args_of(2, "--selftest", "")))
    val st2 = test_miss(self_test(ingress_args_of(3, "--selftest", "more")))
    val fd = test_miss(fold_dump(ingress_args_of(3, "--fold-dump", "/note.md"), "/note.md"))
    val fd_alone = test_miss(normal_with(ingress_args_of(2, "--fold-dump", ""), "--fold-dump"))
    (* this harness runs with one argument, the scratch directory *)
    val own = test_miss(normal_with(ingress_args(pf | ), dir))
in
    (none + vault + extra + st) + (st2 + fd + fd_alone + own)
end

fun env_set_value(pf: !Ingress | name: string, want: string): bool =
    case+ ingress_env(pf | name) of
    | ~EnvSet(v) => c_strcmp(v, want) = 0
    | ~EnvEmpty() => false
    | ~EnvUnset() => false

fun env_is_empty(pf: !Ingress | name: string): bool =
    case+ ingress_env(pf | name) of
    | ~EnvSet(_) => false
    | ~EnvEmpty() => true
    | ~EnvUnset() => false

fun env_is_unset(pf: !Ingress | name: string): bool =
    case+ ingress_env(pf | name) of
    | ~EnvSet(_) => false
    | ~EnvEmpty() => false
    | ~EnvUnset() => true

fun env_cases(pf: !Ingress | ): Nat = let
    val _ = set_env("ANTHRACITE_INGRESS_TEST_SET", "value", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_EMPTY", "", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_ON", "1", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_OFF", "0", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BAD", "yes", 1)
    val present = test_miss(env_set_value(pf | "ANTHRACITE_INGRESS_TEST_SET", "value"))
    val empty = test_miss(env_is_empty(pf | "ANTHRACITE_INGRESS_TEST_EMPTY"))
    val missing = test_miss(env_is_unset(pf | "ANTHRACITE_INGRESS_TEST_UNSET"))
    val on = test_miss(ingress_env_switch(
        pf | "ANTHRACITE_INGRESS_TEST_ON",
        false,
        "test_switch_default"
    ))
    val off = test_miss(not(ingress_env_switch(
        pf | "ANTHRACITE_INGRESS_TEST_OFF",
        true,
        "test_switch_default"
    )))
    (* rejected (logged): a value that is neither 1 nor 0, and an empty one *)
    val bad = test_miss(ingress_env_switch(
        pf | "ANTHRACITE_INGRESS_TEST_BAD",
        true,
        "test_switch_default"
    ))
    val bad_empty = test_miss(not(ingress_env_switch(
        pf | "ANTHRACITE_INGRESS_TEST_EMPTY",
        false,
        "test_switch_default"
    )))
    val unset_default = test_miss(ingress_env_switch(
        pf | "ANTHRACITE_INGRESS_TEST_UNSET",
        true,
        "test_switch_default"
    ))
    val path = test_miss(c_strcmp(
        ingress_env_path(pf | "ANTHRACITE_INGRESS_TEST_SET", "test_path_default"),
        "value"
    )
        = 0)
    (* rejected (logged): an empty path reads as unset *)
    val path_empty = test_miss(cstr_is_empty(ingress_env_path(
        pf | "ANTHRACITE_INGRESS_TEST_EMPTY",
        "test_path_default"
    )))
    val path_unset = test_miss(cstr_is_empty(ingress_env_path(
        pf | "ANTHRACITE_INGRESS_TEST_UNSET",
        "test_path_default"
    )))
in
    (present + empty + missing + on)
        + (off + bad + bad_empty + unset_default)
        + (path + path_empty + path_unset)
end

fun bytes_given(r: EnvBytes, want: llint): bool = r.given andalso g0int_eq(r.bytes, want)

fun bytes_absent(r: EnvBytes): bool = not(r.given) andalso g0int_eq(r.bytes, 0LL)

(* A byte count variable: digits only, up to INGRESS_ENV_BYTES_MAX. Unset is not given and
   not logged; empty, a sign, a unit or any other character is rejected as malformed, a
   count past the maximum as out_of_range (each logged once, fallback test_bytes_default). *)
fun env_bytes_cases(pf: !Ingress | ): Nat = let
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES", "209715200", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES_ZERO", "0", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES_MAX", "4611686018427387904", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES_UNIT", "200M", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES_SIGN", "-5", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES_OVER", "4611686018427387905", 1)
    val _ = set_env("ANTHRACITE_INGRESS_TEST_BYTES_HUGE", "99999999999999999999999", 1)
    val fallback = "test_bytes_default"
    val valid = test_miss(bytes_given(
        ingress_env_bytes(pf | "ANTHRACITE_INGRESS_TEST_BYTES", fallback),
        209715200LL
    ))
    val zero = test_miss(bytes_given(
        ingress_env_bytes(pf | "ANTHRACITE_INGRESS_TEST_BYTES_ZERO", fallback),
        0LL
    ))
    val most = test_miss(bytes_given(
        ingress_env_bytes(pf | "ANTHRACITE_INGRESS_TEST_BYTES_MAX", fallback),
        INGRESS_ENV_BYTES_MAX
    ))
    val unset = test_miss(bytes_absent(ingress_env_bytes(
        pf | "ANTHRACITE_INGRESS_TEST_BYTES_UNSET",
        fallback
    )))
    (* rejected (logged) *)
    val empty =
        test_miss(bytes_absent(ingress_env_bytes(pf | "ANTHRACITE_INGRESS_TEST_EMPTY", fallback)))
    val unit = test_miss(bytes_absent(ingress_env_bytes(
        pf | "ANTHRACITE_INGRESS_TEST_BYTES_UNIT",
        fallback
    )))
    val sign = test_miss(bytes_absent(ingress_env_bytes(
        pf | "ANTHRACITE_INGRESS_TEST_BYTES_SIGN",
        fallback
    )))
    val over = test_miss(bytes_absent(ingress_env_bytes(
        pf | "ANTHRACITE_INGRESS_TEST_BYTES_OVER",
        fallback
    )))
    val huge = test_miss(bytes_absent(ingress_env_bytes(
        pf | "ANTHRACITE_INGRESS_TEST_BYTES_HUGE",
        fallback
    )))
in
    (valid + zero + most + unset) + (empty + unit + sign) + (over + huge)
end

(* The tick as nanoseconds, to compare with ingress_now. *)
fun tick_ns(t: Tick): llint =
    g0int2int_int_llint(t.seconds) * 1000000000LL + g0int2int_int_llint(t.nanos)

(* The clock never runs backwards: ingress_now and the Tick the shell times passes with agree. *)
fun clock_steps{n:nat} .<n>. (pf: !Ingress | left: int(n), last: llint): bool =
    if left = 0 then
        true
    else let
        val now = ingress_now(pf | )
        val read = tick_ns(ingress_tick(pf | ))
    in
        if now >= last andalso read >= now then
            clock_steps(pf | left - 1, read)
        else
            false
    end

fun clock_cases(pf: !Ingress | ): Nat = let
    val first = ingress_now(pf | )
    val steady = clock_steps(pf | 1000, first)
    val () = ingress_pause(pf | 2000)
    val later = ingress_now(pf | )
in
    test_miss(steady) + test_miss(later > first)
end

fun lock_busy_pid(lock: !InstanceLock): bool =
    case+ lock of
    | LockBusy(pid) => (
            case+ pid of
              Some_vt(n) => n > 0
            | None_vt() => false
        )
    | LockHeld(_) => false
    | LockUnavailable(_) => false

fun lock_held(lock: !InstanceLock): bool =
    case+ lock of
    | LockHeld(_) => true
    | LockBusy(_) => false
    | LockUnavailable(_) => false

fun lock_unavailable(lock: !InstanceLock): bool =
    case+ lock of
    | LockUnavailable(_) => true
    | LockHeld(_) => false
    | LockBusy(_) => false

fun lock_cases(pf: !Ingress | dir: string): Nat = let
    val path = path_in(dir, "instance.lock")
    val first = ingress_instance_lock(pf | buf_cstr(path))
    val second = ingress_instance_lock(pf | buf_cstr(path))
    val held = test_miss(lock_held(first))
    val busy = test_miss(lock_busy_pid(second))
    val () = ingress_instance_release(pf | second)
    val () = ingress_instance_release(pf | first)
    val again = ingress_instance_lock(pf | buf_cstr(path))
    val reheld = test_miss(lock_held(again))
    val () = ingress_instance_release(pf | again)
    val gone = ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
    val () = buf_free(path)
    val nowhere = ingress_instance_lock(pf | "/ingress-contracts/no-such-dir/instance.lock")
    val unavailable = test_miss(lock_unavailable(nowhere))
    val () = ingress_instance_release(pf | nowhere)
in
    (held + busy + reheld) + (test_miss(gone) + unavailable)
end

fun process_cases(pf: !Ingress | dir: string): Nat =
    args_cases(pf | dir)
        + env_cases(pf | )
        + env_bytes_cases(pf | )
        + clock_cases(pf | )
        + lock_cases(pf | dir)

(* ---- Effect requests (phase 6) --------------------------------------------- *)

fun dir_count{n:nat} .<n>. (xs: !DirList(n), files: Nat, subs: Nat): @(Nat, Nat) =
    case+ xs of
    | DirListNil() => @(files, subs)
    | DirListCons(name, kind, rest) => (
            case+ kind of
            | KindFile() => dir_count(rest, files + 1, subs)
            | KindDir() => dir_count(
                    rest,
                    files,
                    (
                        if buf_byte_is(name, 0, 46) then
                            subs
                        else
                            subs + 1
                    )
                )
        )

(* The size of a file; 0 for a directory, nothing or a size that could not be read. *)
fun stat_size(r: !StatRead): Nat =
    case+ r of
    | StatFile(n) => n
    | StatDir() => 0
    | StatMissing() => 0
    | StatFileUnsized(_) => 0

(* Each request is answered by its kind, in order for a batch, as the door's own functions
   answer it: a written file reads back, a note shadow write lands in the unsaved copy (the
   note is untouched), a physical write lands in the note and removes the copy, a listing
   names every entry, a stamp changes when the file does, an operation says it took effect. *)
fun need_cases(pf: !Ingress | dir: string): Nat = let
    val path = path_in(dir, "istek.md")
    val wrote = (
        case+ ingress_answer(pf | NeedWrite(WriteFile(), need_path_of(path), bytes_of("bir\n"))) of
        | ~AnswerWrite(r) => test_miss(ingress_told("selftest", r))
    ): Nat
    val file = (
        case+ ingress_answer(pf | NeedFile(need_path_of(path), 64)) of
        | ~AnswerFile(r) => (
                case+ r of
                | ~FileBytes(b) => let
                        val ok = same_text(b, "bir\n")
                        val () = buf_free(b)
                    in
                        test_miss(ok)
                    end
                | ~FileMissing() => 1
                | ~FileRejected(e) => 1
            )
    ): Nat
    val head = (
        case+ ingress_answer(pf | NeedHead(need_path_of(path), 2)) of
        | ~AnswerHead(r) => (
                case+ r of
                | ~FileBytes(b) => let
                        val ok = same_text(b, "bi")
                        val () = buf_free(b)
                    in
                        test_miss(ok)
                    end
                | ~FileMissing() => 1
                | ~FileRejected(e) => 1
            )
    ): Nat
    val stamp1 = answer_stamp(ingress_answer(pf | NeedStamp(need_path_of(path))))
    val shadow = (
        case+ ingress_answer(
            pf | NeedWrite(WriteNoteShadow(), need_path_of(path), bytes_of("iki\n"))
        ) of
        | ~AnswerWrite(r) => test_miss(ingress_told("selftest", r))
    ): Nat
    val state1 = (
        case+ ingress_answer(pf | NeedNoteState(need_path_of(path), false)) of
        ~AnswerNoteState(s) => s
    ): NoteState
    val shadowed = test_miss(state1.exists andalso state1.shadow)
    val src1 = answer_source_stamp(ingress_answer(pf | NeedSourceStamp(need_path_of(path))))
    val note = (
        case+ ingress_answer(pf | NeedNote(need_path_of(path))) of
        | ~AnswerNote(r) => (
                case+ r of
                | ~NoteRead(t) => let
                        val+ ~NoteText(b) = t
                        val ok = same_text(b, "iki\n")
                        val () = buf_free(b)
                    in
                        test_miss(ok)
                    end
                | ~NoteMissing() => 1
                | ~NoteRejected(e) => 1
            )
    ): Nat
    val physical = (
        case+ ingress_answer(
            pf | NeedWrite(WriteNotePhysical(), need_path_of(path), bytes_of("uc\n"))
        ) of
        | ~AnswerWrite(r) => test_miss(ingress_told("selftest", r))
    ): Nat
    val state2 = (
        case+ ingress_answer(pf | NeedNoteState(need_path_of(path), false)) of
        ~AnswerNoteState(s) => s
    ): NoteState
    val unshadowed = test_miss(state2.exists andalso not(state2.shadow) andalso src1.shadow)
    val stamp2 = answer_stamp(ingress_answer(pf | NeedStamp(need_path_of(path))))
    val changed = (
        case+ stamp1 of
        | ~Some_vt(a) => (
                case+ stamp2 of
                  ~Some_vt(b) => test_miss(not(file_stamp_same(a, b)))
                | ~None_vt() => 1
            )
        | ~None_vt() => (
                case+ stamp2 of
                  ~Some_vt(b) => 1
                | ~None_vt() => 1
            )
    ): Nat
    val sub = path_in(dir, "istek-alt")
    val made = (
        case+ ingress_answer(pf | NeedOp(FsMkdir(need_path_of(sub)))) of
        ~AnswerOp(r) => test_miss(ingress_told("selftest", r))
    ): Nat
    val listed = (
        case+ answer_dir(ingress_answer(pf | NeedDir(need_path(dir)))) of
        | ~DirListed(xs) => let
                val @(files, subs) = dir_count(xs, 0, 0)
                val () = dir_list_free(xs)
            in
                test_miss(igt(files, 0) andalso igt(subs, 0))
            end
        | ~DirCut(xs, _) => let
                val () = dir_list_free(xs)
            in
                1
            end
        | ~DirMissing() => 1
        | ~DirRefused(_) => 1
    ): Nat
    (* a batch: two stats answered in order *)
    val batch =
        NeedsCons(NeedStat(need_path_of(sub)), NeedsCons(NeedStat(need_path_of(path)), NeedsNil()))
    val ordered = (
        case+ ingress_answer_all(pf | batch) of
        | ~AnswersCons(a1, rest) => (
                case+ rest of
                | ~AnswersCons(a2, tail) => let
                        val+ ~AnswersNil() = tail
                        val+ ~AnswerStat(s1) = a1
                        val+ ~AnswerStat(s2) = a2
                        val ok =
                            stat_is_dir(s1)
                                andalso stat_exists(s2)
                                andalso not(stat_is_dir(s2))
                                andalso ieq(stat_size(s2), 3)
                        val () = stat_read_free(s1)
                        val () = stat_read_free(s2)
                    in
                        test_miss(ok)
                    end
            )
    ): Nat
    val removed = (
        case+ ingress_answer(pf | NeedOp(FsRmdir(need_path_of(sub)))) of
        ~AnswerOp(r) => test_miss(ingress_told("selftest", r))
    ): Nat
    val unlinked = (
        case+ ingress_answer(pf | NeedOp(FsUnlink(need_path_of(path)))) of
        ~AnswerOp(r) => test_miss(ingress_told("selftest", r))
    ): Nat
    val gone = (
        case+ ingress_answer(pf | NeedStat(need_path_of(path))) of
        | ~AnswerStat(r) => let
                val ok = not(stat_exists(r))
                val () = stat_read_free(r)
            in
                test_miss(ok)
            end
    ): Nat
    val () = buf_free(sub)
    val () = buf_free(path)
    val errors =
        wrote
            + file
            + head
            + shadow
            + shadowed
            + note
            + physical
            + unshadowed
            + changed
            + made
            + listed
            + ordered
            + removed
            + unlinked
            + gone
    val () = println!("event=ingress_contract case=needs errors=", errors)
in
    errors
end

(* ---- Failed effects ---------------------------------------------------------- *)

fun failed_as(r: Effected, want: string): Nat =
    case+ r of
    | ~EffectDone() => 1
    | ~EffectFailed(e) => test_miss(ieq(c_strcmp(ingress_error_name(e), want), 0))

fun note_shadowed(pf: !Ingress | path: !Buf): bool = let
    val s = answer_note_state(ingress_answer(pf | NeedNoteState(need_path_of(path), false)))
in
    s.shadow
end

fun note_put(pf: !Ingress | to: WriteTo, path: !Buf, text: string): bool =
    ingress_told(
        "selftest",
        answer_written(ingress_answer(pf | NeedWrite(to, need_path_of(path), bytes_of(text))))
    )

(* A note save that fails (its directory is not there) leaves the unsaved copy and the base of the
   edits; the save that succeeds later removes both. *)
fun unsaved_kept_case(pf: !Ingress | dir: string): Nat = let
    val folder = path_in(dir, "sonradan")
    val path = path_in(dir, "sonradan/not.md")
    val put =
        note_put(pf | WriteNoteShadow(), path, "yeni\n")
            andalso note_put(pf | WriteNoteBase(), path, "eski\n")
    val failed = not(note_put(pf | WriteNotePhysical(), path, "yeni\n"))
    val kept = note_shadowed(pf | path)
    val base = (
        case+ answer_note_base(ingress_answer(pf | NeedNoteBase(need_path_of(path)))) of
        | ~FileBytes(b) => let
                val same = same_text(b, "eski\n")
                val () = buf_free(b)
            in
                same
            end
        | ~FileMissing() => false
        | ~FileRejected(_) => false
    ): bool
    val made = ingress_told("selftest", ingress_mkdir(pf | buf_cstr(folder)))
    val saved = note_put(pf | WriteNotePhysical(), path, "yeni\n")
    val cleared = not(note_shadowed(pf | path))
    val gone =
        ingress_told("selftest", ingress_unlink(pf | buf_cstr(path)))
            andalso ingress_told("selftest", ingress_rmdir(pf | buf_cstr(folder)))
    val () = buf_free(folder)
    val () = buf_free(path)
in
    test_miss(put)
        + test_miss(failed andalso kept andalso base)
        + test_miss(made andalso saved andalso cleared andalso gone)
end

(* A refused effect says why, as far as the door knows it: a system call that failed is io_failed
   (errno is not read), a note write that names no note is missing. *)
fun failure_cases(pf: !Ingress | dir: string): Nat = let
    val nowhere = path_in(dir, "yok-dizin/alt")
    val made = failed_as(ingress_mkdir(pf | buf_cstr(nowhere)), "io_failed")
    val ensured = failed_as(ingress_ensure_dir(pf | buf_cstr(nowhere)), "io_failed")
    val removed = failed_as(ingress_rmdir(pf | buf_cstr(nowhere)), "io_failed")
    val unlinked = failed_as(ingress_unlink(pf | buf_cstr(nowhere)), "io_failed")
    val body = bytes_of("x\n")
    val wrote = failed_as(ingress_write_file(pf | buf_cstr(nowhere), body), "io_failed")
    val () = buf_free(body)
    val copied = (
        case+ ingress_answer(pf | NeedOp(FsCopyFile(need_path_of(nowhere), need_path(dir)))) of
        ~AnswerOp(r) => failed_as(r, "io_failed")
    ): Nat
    val unnamed = (
        case+ ingress_answer(pf | NeedWrite(WriteNotePhysical(), need_path(""), bytes_of("x"))) of
        ~AnswerWrite(r) => failed_as(r, "missing")
    ): Nat
    val () = buf_free(nowhere)
    val kept = unsaved_kept_case(pf | dir)
    val errors = made + ensured + removed + unlinked + wrote + copied + unnamed + kept
    val () = println!("event=ingress_contract case=failures errors=", errors)
in
    errors
end

implement main0() = let
    val (pf | ()) = ingress_open()
    val before = mem_live()
    val errors = (
        if ine(argument_count(), 2) then
            1
        else let
            val dir = argument_at(1)
        in
            missing_cases(pf | dir)
                + valid_cases(pf | dir)
                + invalid_cases(pf | dir)
                + large_note_cases(pf | dir)
                + effect_cases(pf | dir)
                + need_cases(pf | dir)
                + failure_cases(pf | dir)
                + event_cases()
                + config_cases(pf | dir)
                + process_cases(pf | dir)
        end
    ): Nat
    val leaks = test_miss(ieq(before, mem_live()))
    prval () = ingress_close(pf)
    val () = println!("event=ingress_contracts errors=", errors, " buf_errors=", leaks)
in
    if igt(errors + leaks, 0) then exit(1) else ()
end

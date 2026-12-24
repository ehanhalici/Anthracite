(* A broken face from its file to the drawn text: the vendored faces are damaged one place at a time,
   written to a file, loaded as the program loads a face, and a text is laid out and drawn with them.
   A line per damage holds whether the face was taken, the width of the text and the quads drawn;
   the lines before it are the reports the shell prints. After every damage the sound face is loaded
   again and must draw the text as before (recovered).
   Sections: every table of the primary (Latin text) and of the fallback (Arabic text), its record
   pointing outside the file and its first bytes overwritten; every lookup of the fallback's GSUB and
   GPOS overwritten in the file; the same lookups overwritten after the face's shaping cache was
   parsed, which no load does: the faults of foundation/work_tally.sats (TableFault) are reachable
   only so, and this text reaches four of them (the image, a context set, a sequence, a ligature
   table); the others are met by the lookup tests. Last, a line of both scripts whose fallback has
   a broken GSUB.
   Needs a display. Arguments: the generated asset directory, the Unicode source directory, the
   primary face, the fallback face, the file the damaged faces are written to. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "os/cstr.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "gfx/gfx.sats"
#include "support/test_window.hats"
staload "core_runtime/performance.sats"
staload "core_runtime/work_publish.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/private/font_storage.sats"
#include "support/test_font_files.hats"

#define FONT_PIXELS 16
#define FACE_BYTES_MAX 16777216
#define DAMAGED_BYTES 16

(* ---- the tables of a face ---- *)

(* The big-endian word at at; outside the bytes it reads as 0. *)
fun word_at(b: !Buf, at: Nat): [v:nat | v <= 65535] int(v) = let
    val high = buf_peek(b, at)
    and low = buf_peek(b, at + 1)
in
    if high < 0 then
        0
    else if low < 0 then
        0
    else
        256 * high + low
end

(* A table offset; the vendored faces are far below 2^31 bytes. *)
fun offset_at(b: !Buf, at: Nat): Nat = let
    val high = word_at(b, at)
in
    if high <= 32767 then
        65536 * high + word_at(b, at + 2)
    else
        0
end

fun record_at(i: natLte(65535)): Nat = 12 + 16 * i

(* The place of the table named tag, or 0. *)
fun table_at(b: !Buf, tag: string): Nat = let
    fun find{n,i:nat | n + i <= 65535} .<n>. (left: int(n), b: !Buf, tag: string, i: int(i)): Nat =
        if left = 0 then
            0
        else if buf_has_str_at(b, record_at(i), tag) then
            offset_at(b, record_at(i) + 8)
        else
            find(left - 1, b, tag, i + 1)
in
    find(word_at(b, 4), b, tag, 0)
end

fun lookups_at(b: !Buf, table: Nat): Nat = table + word_at(b, table + 8)

fun lookup_at(b: !Buf, table: Nat, i: natLte(65535)): Nat = let
    val list = lookups_at(b, table)
in
    list + word_at(b, list + 2 + 2 * i)
end

(* ---- damage ---- *)
fun overwrite{n,k:nat} .<k>. (left: int(k), b: !BufN(n), at: Nat): void =
    if left = 0 then
        ()
    else if at < bufn_capacity(b) then let
        val () = bufn_set(b, at, 255)
    in
        overwrite(left - 1, b, at + 1)
    end else
        ()

fun damage(b: !Buf, at: Nat, count: Nat): void = let
    val () = buf_index_borrow(b)
    val () = overwrite(count, b, at)
in
    buf_unindex_borrow(b)
end

(* ---- one text drawn with the faces of f ---- *)
typedef Drawn = @{
    width = Nat,
    quads = Nat
}

fun drawn_same(a: Drawn, b: Drawn): bool = (a.width = b.width) andalso (a.quads = b.quads)

fun text_drawn(f: !Font, r: !Rend, s: string): Drawn = let
    var b = buf_make(64)
    val () = buf_push_cstr(b, s)
    val () = rend_begin(r, 640, 480)
    val before = performance_here(PERF_GL_QUADS)
    val length = buf_len(b)
    val width = font_text_result_pixels(f, font_text_draw(f, r, b, length, 20, 40, 0xFFFFFFFFu))
    val () = rend_flush(r)
    val after = performance_here(PERF_GL_QUADS)
    val () = font_work_publish(f)
    val () = buf_free(b)
in
    @{width = width, quads = max(after - before, 0)}
end

(* ---- the face under test ---- *)
datatype FaceSlot =
    | SlotPrimary
    | SlotFallback

fun slot_name(slot: FaceSlot): string =
    case+ slot of
    | SlotPrimary() => "primary"
    | SlotFallback() => "fallback"

fun slot_path(slot: FaceSlot): string =
    case+ slot of
    | SlotPrimary() => argument_at(3)
    | SlotFallback() => argument_at(4)

fun slot_text(slot: FaceSlot): string =
    case+ slot of
    | SlotPrimary() => "Hello, fi world"
    | SlotFallback() => "لا الله مُحَمَّد سلامٌ عَلَيْكُمْ ـَّـً ١٢"

fun slot_load(f: !Font, slot: FaceSlot, path: string): bool =
    case+ slot of
    | SlotPrimary() => font_use_file(f, path)
    | SlotFallback() => font_use_fallback_file(f, path)

(* The bytes of a face; a face that is not there is empty, and every check of it fails. *)
fun face_bytes(path: string): Buf = let
    val (pf | ()) = ingress_open()
    val read = ingress_read_file(pf | path, FACE_BYTES_MAX)
    prval () = ingress_close(pf)
in
    case+ read of
    | ~FileBytes(b) => b
    | ~FileMissing() => buf_make(1)
    | ~FileRejected(_) => buf_make(1)
end

fun recovered(f: !Font, r: !Rend, slot: FaceSlot, sound: Drawn): bool = let
    val loaded = slot_load(f, slot, slot_path(slot))
    val again = text_drawn(f, r, slot_text(slot))
in
    loaded andalso drawn_same(sound, again)
end

(* The damaged bytes written, loaded and drawn; then the sound face again. *)
fun file_drawn(f: !Font, r: !Rend, slot: FaceSlot, sound: Drawn, b: Buf): void = let
    val wrote = fs_write_buf(argument_at(5), b, buf_len(b))
    val () = buf_free(b)
    val loaded = slot_load(f, slot, argument_at(5))
    val d = text_drawn(f, r, slot_text(slot))
    val () = print!("  written=", wrote = 1, " loaded=", loaded, " width=", d.width)
in
    println!(" quads=", d.quads, " recovered=", recovered(f, r, slot, sound))
end

(* ---- every table of a face ---- *)
fun print_tag(b: !Buf, at: Nat): void = let
    fun chars{k:nat} .<k>. (left: int(k), b: !Buf, at: Nat): void =
        if left = 0 then
            ()
        else let
            val () = print!(int2char0(buf_peek(b, at)))
        in
            chars(left - 1, b, at + 1)
        end
in
    chars(4, b, at)
end

fun table_cases{n,i:nat | n + i <= 65535} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    slot: FaceSlot,
    sound: Drawn,
    face: !Buf,
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val record = record_at(i)
        val () = print!("table ")
        val () = print_tag(face, record)
        val () = println!(" outside")
        val outside = buf_clone(face, 1)
        val () = damage(outside, record + 8, 4)
        val () = file_drawn(f, r, slot, sound, outside)
        val () = print!("table ")
        val () = print_tag(face, record)
        val () = println!(" overwritten")
        val overwritten = buf_clone(face, 1)
        val () = damage(overwritten, offset_at(face, record + 8), DAMAGED_BYTES)
        val () = file_drawn(f, r, slot, sound, overwritten)
    in
        table_cases(left - 1, f, r, slot, sound, face, i + 1)
    end

fun face_cases(f: !Font, r: !Rend, slot: FaceSlot): void = let
    val () = println!("section ", slot_name(slot))
    val sound = text_drawn(f, r, slot_text(slot))
    val () = println!("sound width=", sound.width, " quads=", sound.quads)
    val face = face_bytes(slot_path(slot))
    val cut = buf_clone(face, 1)
    val () = buf_truncate(cut, half(buf_len(face)))
    val () = println!("half the file")
    val () = file_drawn(f, r, slot, sound, cut)
    val () = table_cases(word_at(face, 4), f, r, slot, sound, face, 0)
in
    buf_free(face)
end

(* ---- every lookup of the fallback ---- *)
datatype Damaged =
    | InFile
    | AfterParse

fun damage_name(how: Damaged): string =
    case+ how of
    | InFile() => "in_file"
    | AfterParse() => "after_parse"

(* The bytes put in the fallback's place while its shaping cache stays: swap_fb trades the bytes and
   leaves the caches, and put_file drops only the primary's. *)
fun fallback_changed(f: !Font, b: Buf): void = let
    val () = swap_fb(f)
    val () = put_file(f, b)
in
    swap_fb(f)
end

(* The sound face is loaded and its cache parsed by another text; then its bytes change. *)
fun changed_drawn(f: !Font, r: !Rend, sound: Drawn, b: Buf): void = let
    val slot = SlotFallback()
    val loaded = slot_load(f, slot, slot_path(slot))
    val warm = text_drawn(f, r, "نص")
    val () = fallback_changed(f, b)
    val d = text_drawn(f, r, slot_text(slot))
    val () = print!("  loaded=", loaded, " warm=", warm.quads, " width=", d.width)
in
    println!(" quads=", d.quads, " recovered=", recovered(f, r, slot, sound))
end

fun damaged_drawn(f: !Font, r: !Rend, how: Damaged, sound: Drawn, b: Buf): void =
    case+ how of
    | InFile() => file_drawn(f, r, SlotFallback(), sound, b)
    | AfterParse() => changed_drawn(f, r, sound, b)

(* The first subtable of each lookup, behind its format word. *)
fun lookup_cases{n,i:nat | n + i <= 65535} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    how: Damaged,
    sound: Drawn,
    face: !Buf,
    tag: string,
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val lookup = lookup_at(face, table_at(face, tag), i)
        val () = println!("lookup ", tag, " ", i, " type=", word_at(face, lookup))
        val b = buf_clone(face, 1)
        val () = damage(b, lookup + word_at(face, lookup + 6) + 2, DAMAGED_BYTES)
        val () = damaged_drawn(f, r, how, sound, b)
    in
        lookup_cases(left - 1, f, r, how, sound, face, tag, i + 1)
    end

fun table_lookup_cases(
    f: !Font,
    r: !Rend,
    how: Damaged,
    sound: Drawn,
    face: !Buf,
    tag: string
): void =
    lookup_cases(
        word_at(face, lookups_at(face, table_at(face, tag))),
        f,
        r,
        how,
        sound,
        face,
        tag,
        0
    )

fun lookups_damaged(f: !Font, r: !Rend, how: Damaged): void = let
    val () = println!("section lookups_", damage_name(how))
    val sound = text_drawn(f, r, slot_text(SlotFallback()))
    val () = println!("sound width=", sound.width, " quads=", sound.quads)
    val face = face_bytes(slot_path(SlotFallback()))
    val () = table_lookup_cases(f, r, how, sound, face, "GSUB")
    val () = table_lookup_cases(f, r, how, sound, face, "GPOS")
in
    buf_free(face)
end

(* Bytes shorter than those the cache was parsed from. *)
fun image_shortened(f: !Font, r: !Rend): void = let
    val () = println!("section image_shortened")
    val sound = text_drawn(f, r, slot_text(SlotFallback()))
    val face = face_bytes(slot_path(SlotFallback()))
    val short = buf_make(64)
    val () = buf_free(face)
in
    changed_drawn(f, r, sound, short)
end

(* A line of both scripts: the primary is sound, the fallback's GSUB is not. *)
fun mixed_line(f: !Font, r: !Rend): void = let
    val () = println!("section mixed_line")
    val slot = SlotFallback()
    val sound = text_drawn(f, r, "abc سلام")
    val face = face_bytes(slot_path(slot))
    val () = damage(face, table_at(face, "GSUB"), DAMAGED_BYTES)
    val wrote = fs_write_buf(argument_at(5), face, buf_len(face))
    val () = buf_free(face)
    val loaded = slot_load(f, slot, argument_at(5))
    val d = text_drawn(f, r, "abc سلام")
    val () = println!("sound width=", sound.width, " quads=", sound.quads)
in
    println!("  written=", wrote = 1, " loaded=", loaded, " width=", d.width, " quads=", d.quads)
end

fun started(f: !Font): bool = let
    val primary = font_use_file(f, argument_at(3))
    val fallback = font_use_fallback_file(f, argument_at(4))
    val () = font_set_px(f, FONT_PIXELS)
    val location: NativeAssetLocation = @{generated = argument_at(1), source = argument_at(2)}
    val enabled =
        case+ font_text_enable(f, location) of
        | ~FontTextEnabled() => true
        | ~FontTextAlreadyEnabled() => true
        | ~FontTextAssetsFailed(_) => false
in
    primary andalso fallback andalso enabled
end

fun cases(f: !Font, r: !Rend): void = let
    val () = face_cases(f, r, SlotPrimary())
    val () = face_cases(f, r, SlotFallback())
    val () = lookups_damaged(f, r, InFile())
    val () = lookups_damaged(f, r, AfterParse())
    val () = image_shortened(f, r)
in
    mixed_line(f, r)
end

fun with_display(): bool =
    case+ test_window_open() of
    | ~TestWindowNone() => false
    | ~TestWindowOpen(p, r) => let
            val () = rend_begin(r, 640, 480)
            val f = font_open()
            val () = performance_enable(1)
            val ready = started(f)
            val () = if ready then cases(f, r) else ()
            val () = font_free(f)
            val () = test_window_close(p, r)
        in
            ready
        end

implement main0() =
    if ine(argument_count(), 6) then
        exit(2)
    else if with_display() then
        ()
    else
        exit(1)

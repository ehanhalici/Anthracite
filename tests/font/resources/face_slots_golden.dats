(* Face slot fingerprint: what the Font answers while the fallback, symbol or emoji face is swapped
   into the primary's place (swap_fb, swap_sy, swap_em), after it is swapped back, when the slot is
   empty and after another face replaced the one in the slot. For each step, over sampled ranges of
   code points: the glyph id (character map), its advance (hmtx) and its decoded outline (bytes,
   glyph locations, CFF context). golden_check.py keeps every 64th glyph and a SHA-256 per section.
   Arguments: the primary, fallback, symbol, emoji and replacement face files. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "data_font/resources/font.sats"
#include "support/test_font_files.hats"
staload "data_font/private/font_storage.sats"
staload "data_font/raster/private/font_outline_compound.sats"
staload "data_font/raster/private/font_outline_cff.sats"

datatype Slot =
    | SlotFallback
    | SlotSymbol
    | SlotEmoji

fun slot_name(slot: Slot): string =
    case+ slot of
    | SlotFallback() => "fallback"
    | SlotSymbol() => "symbol"
    | SlotEmoji() => "emoji"

fun slot_swap(f: !Font, slot: Slot): void =
    case+ slot of
    | SlotFallback() => swap_fb(f)
    | SlotSymbol() => swap_sy(f)
    | SlotEmoji() => swap_em(f)

fun slot_install(f: !Font, slot: Slot, path: string): bool =
    case+ slot of
    | SlotFallback() => font_use_fallback_file(f, path)
    | SlotSymbol() => font_use_symbol_file(f, path)
    | SlotEmoji() => font_use_emoji_file(f, path)

fun print_ends{i,r:nat | i + r <= CONTOUR_CAP} .<r>. (left: int(r), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", end_get(f, i))
    in
        print_ends(left - 1, f, i + 1)
    end

fun print_points{i,r:nat | i + r <= POINT_LIMIT} .<r>. (left: int(r), f: !Font, i: int(i)): void =
    if left = 0 then
        ()
    else let
        val () = print!(" ", pt_x(f, i), ",", pt_y(f, i), ",", pt_on(f, i))
    in
        print_points(left - 1, f, i + 1)
    end

fun print_glyph{g:nat}(f: !Font, cp: Nat, gid: int(g)): void = let
    val _ =
        if font_outline_is_cff(f) then
            load_cff_outline(f, gid, g1int2int_int_llint(65536))
        else
            load_ttf_outline(f, gid, g1int2int_int_llint(65536))
    val np = font_get_point_count(f)
    val nc = font_get_contour_count(f)
    val () = print!("gid=", gid, " cp=", cp, " advance=", (hmtx_metrics(f, gid)).advance, " ends")
    val () = print_ends(nc, f, 0)
    val () = print!(" pts")
    val () = print_points(np, f, 0)
in
    print_newline()
end

(* A line per mapped code point of the range; the result counts the others. *)
fun print_range{r:nat} .<r>. (left: int(r), f: !Font, cp: Nat, unmapped: int): int =
    if left = 0 then
        unmapped
    else let
        val gid = cmap_gid(f, cp)
    in
        if gid > 0 then let
            val () = print_glyph(f, cp, gid)
        in
            print_range(left - 1, f, cp + 1, unmapped)
        end else
            print_range(left - 1, f, cp + 1, unmapped + 1)
    end

(* Basic Latin, Arabic, arrows to geometric shapes, emoticons. *)
fun print_face(f: !Font, slot: Slot, step: string): void = let
    val () = println!("section ", slot_name(slot), "_", step)
    val () = println!(
        "face units=",
        font_get_units(f),
        " glyphs=",
        font_get_glyph_count(f),
        " ascender=",
        font_get_ascender(f),
        " cff=",
        font_outline_is_cff(f),
        " has=",
        font_has_fb(f),
        ",",
        font_has_sy(f),
        ",",
        font_has_em(f),
        " slot_units=",
        font_get_fallback_units(f),
        ",",
        font_get_symbol_units(f),
        ",",
        font_get_emoji_units(f),
        " slot_glyphs=",
        font_get_fallback_glyph_count(f),
        ",",
        font_get_symbol_glyph_count(f),
        ",",
        font_get_emoji_glyph_count(f)
    )
    val latin = print_range(95, f, 32, 0)
    val arabic = print_range(256, f, 1536, 0)
    val symbols = print_range(1136, f, 8592, 0)
    val emoticons = print_range(80, f, 128512, 0)
in
    println!("unmapped=", latin, ",", arabic, ",", symbols, ",", emoticons)
end

fun print_swapped(f: !Font, slot: Slot, swapped: string, restored: string): void = let
    val () = slot_swap(f, slot)
    val () = print_face(f, slot, swapped)
    val () = slot_swap(f, slot)
in
    print_face(f, slot, restored)
end

(* 0 when both faces load into the slot, 1 otherwise. *)
fun print_slot(f: !Font, slot: Slot, path: string, other: string): int = let
    val () = print_swapped(f, slot, "empty_swapped", "empty_restored")
    val first = slot_install(f, slot, path)
    val () = print_swapped(f, slot, "swapped", "restored")
    val second = slot_install(f, slot, other)
    val () = print_swapped(f, slot, "replaced_swapped", "replaced_restored")
    val third = slot_install(f, slot, path)
in
    if first andalso second andalso third then
        0
    else
        1
end

implement main0() =
    if ine(argument_count(), 6) then
        exit(2)
    else let
        val f = font_open()
        val loaded = font_use_file(f, argument_at(1))
        val other = argument_at(5)
        val fallback = print_slot(f, SlotFallback(), argument_at(2), other)
        val symbol = print_slot(f, SlotSymbol(), argument_at(3), other)
        val emoji = print_slot(f, SlotEmoji(), argument_at(4), other)
        val () = font_free(f)
        val () = println!("live=", mem_live())
    in
        if not(loaded) orelse igt(fallback + symbol + emoji, 0) then
            exit(1)
        else
            ()
    end

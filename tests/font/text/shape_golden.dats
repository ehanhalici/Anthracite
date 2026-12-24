(* Shaping fingerprint: a fixed set of texts shaped on the vendored faces (DejaVu Sans Mono
   primary and symbol, Noto Naskh Arabic fallback, Noto Emoji), one row plan per text at 16 px.
   Every part (kind, logical and source range, bidi level, width, x), the visual order and every
   positioned glyph (gid, scalar, source range, cluster, advance, offset, attachment parent and
   anchor, ligature component) is printed in integer units. golden_check.py compares the output
   byte for byte with tests/font/text/shape_golden.golden; nothing here rewrites the golden.
   Arguments: generated asset directory, Unicode source directory, primary, fallback, symbol and
   emoji face. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "os/process.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "data_font/glyph/position/glyph_position.sats"
staload "core_runtime/work_publish.sats"
#include "support/test_font_files.hats"

#define FONT_PIXELS 16

fun bytes(s: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), s: string, b: !BufN(c), i: int(j)): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(s, i))
        in
            copy(left - 1, s, b, i + 1)
        end else
            ()
in
    let
        val () = copy(n, s, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

(* The glyphs of a run in logical order (the position chain), at most `left` of them. *)
fun glyphs{n:nat} .<n>. (left: int(n), p: !GlyphPositioned(1), node: GlyphLinkId): void =
    if left = 0 then
        ()
    else if node < 0 then
        ()
    else let
        val v = glyph_position_query(p, node)
        val () = println!(
            "  g node=",
            node,
            " gid=",
            v.core.glyph,
            " cp=",
            v.core.scalar,
            " src=",
            v.core.sourceStart,
            "..",
            v.core.sourceEnd,
            " cl=",
            v.core.cluster,
            " adv=",
            v.position.xAdvance,
            ",",
            v.position.yAdvance,
            " off=",
            v.position.xOffset,
            ",",
            v.position.yOffset,
            " parent=",
            v.position.parent,
            " anchor=",
            v.position.anchorX,
            ",",
            v.position.anchorY,
            " lig=",
            v.core.ligature,
            " comp=",
            v.core.component,
            "/",
            v.core.components
        )
    in
        glyphs(left - 1, p, v.links.next)
    end

fun run_dump(run: !FontNativeRun): void = let
    val+ FontNativeRun(p, token) = run
    val meta = glyph_position_meta(p)
    val () = println!(" run live=", meta.live, " used=", meta.used, " font=", token.font)
    val used = airlock_int(meta.used)
in
    if used >= 0 then
        glyphs(used, p, meta.head)
    else
        println!(" run status=rejected reason=negative_used")
end

fun slot_dump(slot: !FontSpanSlot): void =
    case+ slot of
    | Some_vt(run) => run_dump(run)
    | None_vt() => println!(" run none")

fun part_kind(kind: FontSpanPartKind): string =
    case+ kind of
    | SpanTextPart() => "text"
    | SpanTabPart() => "tab"
    | SpanLineEndPart() => "end"
    | SpanSkipPart() => "skip"

fun part_dump(k: int, part: FontSpanPart): void = let
    val () = print!("part ", k, " ")
    val () = print_string(part_kind(part.kind))
    val () = print!(" ", part.start, "..", part.finish)
    val () = print!(" src=", part.sourceStart, "..", part.sourceEnd, " level=", part.level)
in
    println!(" width=", part.width, " x=", part.x)
end

(* Part k with its run slot: the slot array is split at k for the one read and joined again
   before the next part, so the walk is a tail call. *)
fun part_slot_dump{l:addr}{n,k:nat | k < n}(
    pf: !array_v(FontSpanSlot, l, n) | p: ptr(l),
    k: int(k)
): void = let
    prval (before, from) = array_v_split{FontSpanSlot}{l}{n}{k}(pf)
    prval (slot, after) = array_v_uncons(from)
    val q = ptr_add<FontSpanSlot>(p, k)
    val () = slot_dump(!q)
    prval () = pf := array_v_unsplit(before, array_v_cons(slot, after))
in
    ()
end

fun parts_dump{l:addr}{n,k:nat | k <= n} .<n-k>. (
    pf: !array_v(FontSpanSlot, l, n) | p: ptr(l),
    n: int(n),
    parts: !arrayptr(FontSpanPart, n),
    k: int(k)
): void =
    if k = n then
        ()
    else let
        val () = part_dump(k, arrayptr_get_at_gint(parts, k))
        val () = part_slot_dump(pf | p, k)
    in
        parts_dump(pf | p, n, parts, k + 1)
    end

fun order_dump{n,i:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    order: !arrayptr(natLt(n), n),
    n: int(n),
    i: int(i)
): void =
    if i = n then
        print_newline()
    else let
        val () = print!(" ", arrayptr_get_at<natLt(n)>(order, i2sz(i)))
    in
        order_dump(order, n, i + 1)
    end

fun layout_dump{n:nat}(layout: !FontSpanLayoutOf(n)): void = let
    val () = println!("width=", font_span_width(layout), " dir=", font_span_direction(layout))
    val+ @FontSpanLayout(analysis, items, runs, parts, order, count, width, direction) = layout
    val () = print!("order")
    val () = order_dump(order, count, 0)
    val+ @FontSpanRuns(pf, pfgc | p, slots) = runs
    val () = parts_dump(pf | p, slots, parts, 0)
    prval () = fold@(runs)
    prval () = fold@(layout)
in
    ()
end

fun failure_name(e: FontSpanFailure): string =
    case+ e of
    | SpanAnalysis() => "analysis"
    | SpanItems() => "items"
    | SpanContext() => "context"
    | SpanShaping() => "shaping"
    | SpanCapacity() => "capacity"
    | SpanOverflow() => "overflow"
    | SpanParagraph() => "paragraph"
    | SpanMissing() => "missing"
    | SpanUnsupported() => "unsupported"

fun text_dump(f: !Font, label: string, s: string): void = let
    val b = bytes(s)
    val () = println!("== ", label, " bytes=", buf_len(b))
    val plan = font_text_row_plan(f, b, buf_len(b))
    (* The shaping reports (native_span lines) are logged before the dump. *)
    val () = font_work_publish(f)
    val () = (
        case+ plan of
        | ~FontSpanAccepted(layout) => let
                val () = layout_dump(layout)
            in
                font_span_dispose(layout)
            end
        | ~FontSpanRejected(e) => println!("rejected reason=", failure_name(e))
    ): void
in
    buf_free(b)
end

(* Latin ligature and calt candidates, Turkish, combining marks, Greek, Cyrillic, vowelled
   Arabic with lam-alef, Hebrew (no face covers it), bidi mixtures, tabs, symbols and emoji
   (skin tones, a ZWJ family, flags, presentation selectors). *)
fun texts(f: !Font): void = let
    val () = text_dump(f, "latin_ligatures", "Hello, world! fi ffl ffi ff ft st fl")
    val () = text_dump(f, "latin_calt", "-> => != === !== <= >= == www :: ... /* */ // <- |>")
    val () = text_dump(f, "turkish", "Türkçe İıŞşĞğ çÇ öÖ üÜ ılık İstanbul")
    val () = text_dump(f, "combining", "é ä́ x̧̃ Å ñ i̇ ạ̈ e‌́ o̶")
    val () = text_dump(f, "precomposed", "Ünïcödé: ﬁ ǆ Ǆ ǅ ß ẞ Å ñ")
    val () = text_dump(f, "greek", "Ελληνικά ἀρχή ὦ ῥ μ Σ ς λόγος")
    val () = text_dump(f, "cyrillic", "Кириллица Ёё йЙ щЩ ъЪ Ґґ")
    val () = text_dump(f, "arabic", "العربية بَّ مُحَمَّد سلامٌ عَلَيْكُمْ")
    val () = text_dump(f, "arabic_lam_alef", "لا لأ لإ لآ ﻻ الله ٱللَّٰهِ")
    val () = text_dump(f, "arabic_digits", "١٢٣ 123 ٤٥٦")
    val () = text_dump(f, "hebrew", "שָׁלוֹם עוֹלָם")
    val () = text_dump(f, "bidi_ltr", "abc عربي def 12 ghi")
    val () = text_dump(f, "bidi_rtl", "عالم mixed 12 سلام (x) نص")
    val () = text_dump(f, "tabs", "A\tB\ttab\t\tend")
    val () = text_dump(f, "symbols", "✓ ★ → ← ∑ ∞ ≠ ≤ ❝q❞ © ® ™ € £ ¥ § ¶")
    val () = text_dump(f, "emoji", "😀 🚀 ✅ ❤ ❤️ ☺︎")
    val () = text_dump(f, "emoji_tones", "👍 👍🏻 👍🏼 👍🏽 👍🏾 👍🏿 👋🏽")
    val () = text_dump(f, "emoji_zwj", "👨‍👩‍👧 👩‍💻 🏳️‍🌈")
    val () = text_dump(f, "emoji_flags", "🇹🇷 🇺🇸 🇯🇵 🇩🇪")
in
    text_dump(f, "mixed", "Not: **kalın** ve `kod` — مرحبا 👍🏽 Σ=∑ fi")
end

fun enabled(f: !Font): bool = let
    val location: NativeAssetLocation = @{generated = argument_at(1), source = argument_at(2)}
in
    case+ font_text_enable(f, location) of
    | ~FontTextEnabled() => true
    | ~FontTextAlreadyEnabled() => true
    | ~FontTextAssetsFailed(e) => false
end

implement main0() =
    if ine(argument_count(), 7) then
        exit(2)
    else let
        val f = font_open()
        val primary = font_use_file(f, argument_at(3))
        val fallback = font_use_fallback_file(f, argument_at(4))
        val symbol = font_use_symbol_file(f, argument_at(5))
        val emoji = font_use_emoji_file(f, argument_at(6))
        val () = font_set_px(f, FONT_PIXELS)
        val () = println!(
            "faces primary=",
            primary,
            " fallback=",
            fallback,
            " symbol=",
            symbol,
            " emoji=",
            emoji,
            " px=",
            FONT_PIXELS
        )
        val ok = primary andalso fallback andalso symbol andalso emoji andalso enabled(f)
        val () =
            if ok then
                texts(f)
            else
                println!("event=shape_golden status=failed reason=fonts")
        val () = font_free(f)
    in
        if ok then () else exit(1)
    end

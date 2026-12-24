#include "font/native/ownership/font_native_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
#include "support/test_font_files.hats"
staload "foundation/arith.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/span/font_span_paint.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/span/private/font_span_work.sats"
staload "data_font/private/font_native_owner.sats"
staload "data_font/resources/font_owner.sats"
staload "data_font/resources/font_registry.sats"
staload "os/process.sats"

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

fun options(): FontSpanOptions = @{primary = 93, fallback = 94, scale = @{xPpem = 16, yPpem = 16}}

fun ready(s: FontRunStatus): bool =
    case+ s of
    | FontRunReady() => true
    | FontRunFace() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

fun spans(f: !Font, assets: !NativeTextAssets, s: string): FontSpanRead = let
    val b = bytes(s)
    val result = font_span_make(f, assets, b, buf_len(b), options())
    val () = buf_free(b)
in
    result
end

fun drawn{n:nat}(f: !Font, r: !Rend, layout: !FontSpanLayoutOf(n)): bool =
    ready(font_span_paint(f, r, layout, PaintWhole, 30.0, 70.0, 0xFFFFFFFFu))

fun missing_part{n:nat}(layout: !FontSpanLayoutOf(n), index: int): @(bool, FontSpanPart) = let
    val+ FontSpanLayout(a, items, runs, rows, order, count, width, direction) = layout
    val k = airlock_int(index)
    val none: FontSpanPart = @{
        kind = SpanSkipPart(),
        start = 0,
        finish = 0,
        sourceStart = 0,
        sourceEnd = 0,
        level = 0,
        width = 0,
        x = 0
    }
in
    if k < 0 then
        @(false, none)
    else if k >= count then
        @(false, none)
    else
        @(true, font_span_part_at(layout, k))
end

fun notdef_checked{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val @(has, row) = missing_part(layout, 0)
    val ok =
        has
            andalso igt(font_span_width(layout), 0)
            andalso ieq(row.sourceStart, 0)
            andalso ieq(row.sourceEnd, 4)
            andalso drawn(f, r, layout)
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun notdef(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat =
    case+ spans(f, assets, "😀") of
    | ~FontSpanRejected(e) => 1
    | ~FontSpanAccepted(layout) => notdef_checked(f, r, layout)

fun script_checked{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n), label: string): Nat = let
    val width = font_span_width(layout)
    val ok = igt(width, 0) andalso drawn(f, r, layout)
    val () = println!("event=native_span_missing_", label, " width=", width, " ok=", ok)
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun hebrew(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat =
    case+ spans(f, assets, "שלום") of
    | ~FontSpanRejected(e) => 1
    | ~FontSpanAccepted(layout) => script_checked(f, r, layout, "hebrew")

fun surrounded(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat =
    case+ spans(f, assets, "İשלום") of
    | ~FontSpanRejected(e) => 1
    | ~FontSpanAccepted(layout) => script_checked(f, r, layout, "surrounded")

fun still_accepted(f: !Font, r: !Rend, assets: !NativeTextAssets, s: string): Nat = let
    val b = bytes(s)
    val errors: Nat =
        case+ font_span_make(f, assets, b, buf_len(b), options()) of
        | ~FontSpanRejected(e) => 1
        | ~FontSpanAccepted(layout) => let
                val direction = font_span_direction(layout)
                val ok = ready(font_span_check(f, layout))
                val () =
                    println!("event=native_span_missing_accepted direction=", direction, " ok=", ok)
                val () = font_span_dispose(layout)
            in
                test_miss(ok)
            end
    val () = buf_free(b)
in
    errors
end

fun loaded(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val a = notdef(f, r, assets)
    val b = hebrew(f, r, assets)
    val c = surrounded(f, r, assets)
    val d = still_accepted(f, r, assets, "İשלום")
    val e = still_accepted(f, r, assets, "سلام 😀")
    val () = println!(
        "event=native_span_missing notdef=",
        a,
        " hebrew=",
        b,
        " surrounded=",
        c,
        " left=",
        d,
        " right=",
        e
    )
in
    a + b + c + d + e
end

(* Greek is absent from the Arabic-script face installed as primary and fallback here, so only
   the symbol face (DejaVu Sans Mono, argument 3, the face the application vendors) covers it. *)
fun symbol_covered{n:nat}(g: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val symbol = font_native_current(g, GlyphSymbolFace())
    val ok =
        igt(font_span_width(layout), 0)
            andalso drawn(g, r, layout)
            andalso ieq(symbol.font, font_registry_id(g))
    val () =
        println!("event=native_span_missing_symbol width=", font_span_width(layout), " ok=", ok)
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun symbol_spanned(g: !Font, r: !Rend, assets: !NativeTextAssets): Nat =
    case+ spans(g, assets, "μΣα❝❞") of
    | ~FontSpanRejected(e) => 1
    | ~FontSpanAccepted(layout) => symbol_covered(g, r, layout)

fun symbol(r: !Rend, assets: !NativeTextAssets): Nat = let
    val g = font_open()
    val fallback = font_use_fallback_file(g, argument_at(4))
    val primary = font_use_file(g, argument_at(4))
    and covered = font_use_symbol_file(g, argument_at(3))
    val () = font_set_px(g, 16)
    val errors: Nat =
        if fallback andalso primary andalso covered then
            symbol_spanned(g, r, assets)
        else
            1
    val () = font_close(g, r)
in
    errors
end

(* Emoji are absent from every other face here: only the monochrome emoji face (the vendored
   Noto Emoji, opened relative to the source directory the test runs in) covers them, at its
   own advance. *)
fun emoji_covered{n:nat}(g: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val face = font_native_current(g, GlyphEmojiFace())
    val ok =
        igt(font_span_width(layout), 0)
            andalso drawn(g, r, layout)
            andalso ieq(face.font, font_registry_id(g))
    val () = println!("event=native_span_missing_emoji width=", font_span_width(layout), " ok=", ok)
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun emoji_spanned(g: !Font, r: !Rend, assets: !NativeTextAssets): Nat =
    case+ spans(g, assets, "😀✅") of
    | ~FontSpanRejected(e) => 1
    | ~FontSpanAccepted(layout) => emoji_covered(g, r, layout)

fun emoji(r: !Rend, assets: !NativeTextAssets): Nat = let
    val g = font_open()
    val fallback = font_use_fallback_file(g, argument_at(4))
    val primary = font_use_file(g, argument_at(4))
    and covered = font_use_emoji_file(g, "vendor/fonts/noto-emoji/NotoEmoji.ttf")
    val () = font_set_px(g, 16)
    val errors: Nat =
        if fallback andalso primary andalso covered then
            emoji_spanned(g, r, assets)
        else
            1
    val () = font_close(g, r)
in
    errors
end

implement native_span_missing_cases(r, assets) = let
    val f = font_open()
    val primary = font_use_file(f, argument_at(3))
    and fallback = font_use_fallback_file(f, argument_at(4))
    val () = font_set_px(f, 16)
    val errors = (
        if primary andalso fallback then
            ((loaded(f, r, assets) + symbol(r, assets)) + emoji(r, assets))
        else
            1
    ): Nat
    val () = font_close(f, r)
in
    errors
end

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
staload "os/process.sats"

fun bytes(text: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(text) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), s: string, b: !BufN(c), index: int(j)): void =
        if left = 0 then
            ()
        else if index < bufn_capacity(b) then let
            val () = bufn_set(b, index, cstr_byte(s, index))
        in
            copy(left - 1, s, b, index + 1)
        end else
            ()
in
    let
        val () = copy(n, text, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

fun ready(status: FontRunStatus): bool =
    case+ status of
    | FontRunReady() => true
    | FontRunFace() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

fun owner_part{n:nat}(layout: !FontSpanLayoutOf(n), index: int): @(bool, FontSpanPart) = let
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

fun examined{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val @(h0, first) = owner_part(layout, 0)
    val @(h1, second) = owner_part(layout, 1)
    val ok =
        h0
            andalso h1
            andalso ieq(font_span_width(layout), 3259)
            andalso ieq(first.x, 0)
            andalso ieq(second.x, 2468)
            andalso ieq(first.sourceStart, 0)
            andalso ieq(first.sourceEnd, 8)
            andalso ieq(second.sourceStart, 8)
            andalso ieq(second.sourceEnd, 14)
            andalso ieq(font_span_direction(layout), 0)
            andalso ready(font_span_paint(f, r, layout, PaintWhole, 20.0, 40.0, 0xFFFFFFFFu))
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun mixed(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val source = bytes("Ş İ بَّ")
    val result = font_span_make(
        f,
        assets,
        source,
        buf_len(source),
        @{primary = 61, fallback = 62, scale = @{xPpem = 16, yPpem = 16}}
    )
    val () = buf_free(source)
in
    case+ result of
    | ~FontSpanRejected(e) => 1
    | ~FontSpanAccepted(layout) => examined(f, r, layout)
end

fun empty_checked{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val ok =
        ieq(font_span_width(layout), 0)
            andalso ready(font_span_paint(f, r, layout, PaintWhole, 20.0, 40.0, 0xFFFFFFFFu))
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun empty(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val source = buf_make(0)
    val errors: Nat =
        case+ font_span_make(
            f,
            assets,
            source,
            0,
            @{primary = 61, fallback = 62, scale = @{xPpem = 16, yPpem = 16}}
        ) of
        | ~FontSpanRejected(e) => 1
        | ~FontSpanAccepted(layout) => empty_checked(f, r, layout)
    val () = buf_free(source)
in
    errors
end

fun initialized(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val loaded = font_use_file(f, argument_at(3))
    and fb = font_use_fallback_file(f, argument_at(4))
    val () = font_set_px(f, 16)
in
    if loaded andalso fb then
        mixed(f, r, assets) + empty(f, r, assets)
    else
        1
end

implement native_span_cases(r, assets) = let
    val f = font_open()
    val errors: Nat = initialized(f, r, assets)
    val () = font_close(f, r)
    val () = println!("event=native_span_owner errors=", errors)
in
    errors
end

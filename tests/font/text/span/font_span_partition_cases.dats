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

fun ready(s: FontRunStatus): bool =
    case+ s of
    | FontRunReady() => true
    | FontRunFace() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

fun partition_part{n:nat}(layout: !FontSpanLayoutOf(n), index: int): @(bool, FontSpanPart) = let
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

fun alternating{n:nat}(f: !Font, r: !Rend, layout: !FontSpanLayoutOf(n)): bool = let
    val @(h0, first) = partition_part(layout, 0)
    val @(h1, middle) = partition_part(layout, 1)
    val @(h2, last) = partition_part(layout, 2)
    val primary = font_native_current(f, GlyphPrimaryFace())
    and fallback = font_native_current(f, GlyphFallbackFace())
in
    h0
        andalso h1
        andalso h2
        andalso ieq(first.sourceStart, 0)
        andalso ieq(first.sourceEnd, 1)
        andalso ieq(middle.sourceStart, 1)
        andalso ieq(middle.sourceEnd, 2)
        andalso ieq(last.sourceStart, 2)
        andalso ieq(last.sourceEnd, 3)
        andalso ieq(primary.font, 91)
        andalso ieq(fallback.font, 92)
        andalso ieq(font_span_width(layout), 617)
        andalso ready(font_span_paint(f, r, layout, PaintWhole, 20.0, 220.0, 0xFFFFFFFFu))
end

fun cluster{n:nat}(f: !Font, r: !Rend, layout: !FontSpanLayoutOf(n)): bool = let
    val @(h0, first) = partition_part(layout, 0)
    val @(h1, last) = partition_part(layout, 1)
in
    h0
        andalso h1
        andalso ieq(first.start, 0)
        andalso ieq(first.finish, 2)
        andalso ieq(first.sourceStart, 0)
        andalso ieq(first.sourceEnd, 3)
        andalso ieq(last.start, 2)
        andalso ieq(last.sourceStart, 3)
        andalso ieq(last.sourceEnd, 4)
        andalso ready(font_span_paint(f, r, layout, PaintWhole, 20.0, 250.0, 0xFFFFFFFFu))
end

fun examined{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n), count: int): Nat = let
    val+ FontSpanLayout(a, items, runs, rows, order, n, width, direction) = layout
    val ok =
        if ine(n, count) then
            false
        else if ieq(count, 3) then
            alternating(f, r, layout)
        else
            cluster(f, r, layout)
    val () = font_span_dispose(layout)
in
    test_miss(ok)
end

fun shaped(f: !Font, r: !Rend, assets: !NativeTextAssets, s: string, count: int): Nat = let
    val b = bytes(s)
    val result = font_span_make(
        f,
        assets,
        b,
        buf_len(b),
        @{primary = 91, fallback = 92, scale = @{xPpem = 16, yPpem = 16}}
    )
    val () = buf_free(b)
in
    case+ result of
    | ~FontSpanRejected(error) => 1
    | ~FontSpanAccepted(layout) => examined(f, r, layout, count)
end

fun loaded(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val primary = font_use_file(f, argument_at(1))
    and fallback = font_use_fallback_file(f, argument_at(3))
    val () = font_set_px(f, 16)
in
    if primary andalso fallback then
        shaped(f, r, assets, "ABA", 3) + shaped(f, r, assets, "A̸A", 2)
    else
        1
end

implement native_span_partition_cases(r, assets) = let
    val f = font_open()
    val errors: Nat = loaded(f, r, assets)
    val () = font_close(f, r)
    val () = println!("event=native_span_partition errors=", errors)
in
    errors
end

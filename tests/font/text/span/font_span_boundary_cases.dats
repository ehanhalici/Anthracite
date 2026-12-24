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

fun options(): FontSpanOptions = @{primary = 71, fallback = 72, scale = @{xPpem = 16, yPpem = 16}}

fun ready(s: FontRunStatus): bool =
    case+ s of
    | FontRunReady() => true
    | FontRunFace() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

fun face_error(s: FontRunStatus): bool =
    case+ s of
    | FontRunFace() => true
    | FontRunReady() => false
    | FontRunScale() => false
    | FontRunOverflow() => false
    | FontRunRaster() => false
    | FontRunGraph() => false

fun rejected_paragraph(f: !Font, assets: !NativeTextAssets, s: string): Nat = let
    val b = bytes(s)
    val errors: Nat =
        case+ font_span_make(f, assets, b, buf_len(b), options()) of
        | ~FontSpanRejected(e) => 0
        | ~FontSpanAccepted(layout) => let
                val () = font_span_dispose(layout)
            in
                1
            end
    val () = buf_free(b)
in
    errors
end

fun boundary_part{n:nat}(layout: !FontSpanLayoutOf(n), index: int): @(bool, FontSpanPart) = let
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

fun funexamined{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val @(has, row) = boundary_part(layout, 0)
    val ok =
        has
            andalso igt(font_span_width(layout), 0)
            andalso ieq(row.sourceStart, 0)
            andalso ieq(row.sourceEnd, 4)
            andalso ready(font_span_paint(f, r, layout, PaintWhole, 30.0, 70.0, 0xFFFFFFFFu))
    val () = font_span_dispose(layout)
in
    if ok then 0 else 1
end

fun notdef_presentation(f: !Font, r: !Rend, assets: !NativeTextAssets, s: string): Nat = let
    val b = bytes(s)
    val errors: Nat =
        case+ font_span_make(f, assets, b, buf_len(b), options()) of
        | ~FontSpanRejected(e) => 1
        | ~FontSpanAccepted(layout) => funexamined(f, r, layout)
    val () = buf_free(b)
in
    errors
end

fun examined{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    val @(has, row) = boundary_part(layout, 0)
    val ok =
        has
            andalso ieq(font_span_width(layout), 791)
            andalso ieq(font_span_direction(layout), 1)
            andalso ieq(row.sourceStart, 0)
            andalso ieq(row.sourceEnd, 6)
            andalso ieq(row.x, 0)
            andalso ready(font_span_paint(f, r, layout, PaintWhole, 30.0, 70.0, 0xFFFFFFFFu))
    val () = println!(
        "event=native_span_arabic width=",
        font_span_width(layout),
        " direction=",
        font_span_direction(layout),
        " source_start=",
        row.sourceStart,
        " source_end=",
        row.sourceEnd,
        " ok=",
        ok
    )
    val () = font_span_dispose(layout)
in
    if ok then 0 else 1
end

fun arabic(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val b = bytes("بَّ")
    val errors: Nat =
        case+ font_span_make(f, assets, b, buf_len(b), options()) of
        | ~FontSpanRejected(e) => 1
        | ~FontSpanAccepted(layout) => examined(f, r, layout)
    val () = buf_free(b)
in
    errors
end

fun arabic_primary(r: !Rend, assets: !NativeTextAssets): Nat = let
    val f = font_open()
    (* Occupy the fallback slot with a checked fixture lacking Arabic. This
     prevents font_use_file's system-font discovery from changing the test. *)
    val fallback = font_use_fallback_file(f, argument_at(1))
    val primary = font_use_file(f, argument_at(4))
    val () = font_set_px(f, 16)
    val errors: Nat =
        if primary andalso fallback then
            arabic(f, r, assets)
        else
            1
    val () = font_close(f, r)
in
    errors
end

fun long_examined{n:nat}(layout: FontSpanLayoutOf(n)): Nat = let
    val @(has, row) = boundary_part(layout, 0)
    val ok =
        has
            andalso ieq(font_span_width(layout), 1579520)
            andalso ieq(row.finish, 2560)
            andalso ieq(row.sourceEnd, 2560)
    val () = font_span_dispose(layout)
in
    if ok then 0 else 1
end

fun long_span(f: !Font, assets: !NativeTextAssets): Nat = let
    val bn = bufn_make(2560)

    fun fill{c,n,i:nat | n + i <= c} .<n>. (left: int(n), b: !BufN(c), i: int(i)): void =
        if left = 0 then
            ()
        else let
            val () = bufn_set(b, i, 65)
        in
            fill(left - 1, b, i + 1)
        end

    val () = fill(2560, bn, 0)
    var b = buf_index_close(bn)
    val () = buf_extend(b, 2560)
    val errors: Nat =
        case+ font_span_make(f, assets, b, 2560, options()) of
        | ~FontSpanRejected(e) => 1
        | ~FontSpanAccepted(layout) => long_examined(layout)
    val () = buf_free(b)
in
    errors
end

fun stale_examined{n:nat}(f: !Font, r: !Rend, layout: FontSpanLayoutOf(n)): Nat = let
    (* Only the second face changes: preflight must reject the entire snapshot. *)
    val loaded = font_use_fallback_file(f, argument_at(4))
    val ok =
        loaded
            andalso face_error(font_span_check(f, layout))
            andalso face_error(font_span_paint(f, r, layout, PaintWhole, 30.0, 100.0, 0xFFFFFFFFu))
    val () = font_span_dispose(layout)
in
    if ok then 0 else 1
end

fun stale(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val b = bytes("Ş İ بَّ")
    val errors: Nat =
        case+ font_span_make(f, assets, b, buf_len(b), options()) of
        | ~FontSpanRejected(e) => 1
        | ~FontSpanAccepted(layout) => stale_examined(f, r, layout)
    val () = buf_free(b)
in
    errors
end

fun loaded(f: !Font, r: !Rend, assets: !NativeTextAssets): Nat = let
    val primary = font_use_file(f, argument_at(3))
    and fallback = font_use_fallback_file(f, argument_at(4))
    val () = font_set_px(f, 16)
in
    if primary andalso fallback then let
        val long_errors = long_span(f, assets)
        and paragraph_errors = rejected_paragraph(f, assets, "a\nb")
        val coverage_errors = notdef_presentation(f, r, assets, "􏿿")
        and stale_errors = stale(f, r, assets)
        val () = println!(
            "event=native_span_checks long=",
            long_errors,
            " paragraph=",
            paragraph_errors,
            " coverage=",
            coverage_errors,
            " stale=",
            stale_errors
        )
    in
        long_errors + paragraph_errors + coverage_errors + stale_errors
    end else
        1
end

implement native_span_boundary_cases(r, assets) = let
    val f = font_open()
    val errors: Nat = (loaded(f, r, assets) + arabic_primary(r, assets))
    val () = font_close(f, r)
    val () = println!("event=native_span_boundaries errors=", errors)
in
    errors
end

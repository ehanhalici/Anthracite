#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "font/resources/font_fixture.sats"

fun component_bytes(flags: int, a: int, c: int): Buf = let
    val b = buf_make(16)
    val () = fixture_put16(b, 0, flags)
    val () = fixture_put16(b, 2, 1)
    val () = fixture_put16(b, 4, a)
    val () = fixture_put16(b, 6, c)
    val () = buf_fill(b)
in
    b
end

(* The record is read from the first size bytes of the buffer (the glyph), under a glyph count of 3. *)
fun read_in{c,l:nat}(b: !BufN(c), size: int(l)): ComponentReadOf(0, l) = let
    val len = bufn_len(b)
in
    if size <= len then
        glyph_component_read(b, 0, size, 0, 3)
    else
        InvalidComponent()
end

fun read_component{l:nat}(b: !Buf, size: int(l)): ComponentReadOf(0, l) = let
    val () = buf_index_borrow(b)
    val result = read_in(b, size)
    val () = buf_unindex_borrow(b)
in
    result
end

fun unsigned_points(): int = let
    val b = component_bytes(1, 40000, 60000)
    val ok =
        case+ read_component(b, 8) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) =>
            c.placement.points
                andalso ieq(c.placement.first, 40000)
                andalso ieq(c.placement.second, 60000)
    val () = buf_free(b)
in
    if ok then 0 else 1
end

fun unsigned_bytes(): int = let
    val b = component_bytes(0, 0, 0)
    val () = fixture_put16(b, 4, 51450) (* bytes 200, 250 *)
    val ok =
        case+ read_component(b, 6) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) =>
            c.placement.points
                andalso ieq(c.placement.first, 200)
                andalso ieq(c.placement.second, 250)
    val () = buf_free(b)
in
    if ok then 0 else 1
end

fun signed_bytes(): int = let
    val b = component_bytes(2, 0, 0)
    val () = fixture_put16(b, 4, 51450) (* bytes 200, 250 *)
    val ok =
        case+ read_component(b, 6) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) =>
            if c.placement.points then
                false
            else
                ieq(c.placement.first, ~56) andalso ieq(c.placement.second, ~6)
    val () = buf_free(b)
in
    if ok then 0 else 1
end

fun transformed_offset(flags: int, dx: double, dy: double): int = let
    val b = component_bytes(flags, 100, 200)
    val () = fixture_put16(b, 8, 8192)
    val ok =
        case+ read_component(b, 10) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) => let
                val parent = @{
                    matrix = @{xx = 0.0, xy = ~1.0, yx = 1.0, yy = 0.0},
                    dx = 10.0,
                    dy = 20.0
                }
                val placed = glyph_component_transform(parent, c)
            in
                placed.dx = dx andalso placed.dy = dy
            end
    val () = buf_free(b)
in
    if ok then 0 else 1
end

fun off_diagonal(): int = let
    val b = component_bytes(131, 0, 0)
    val () = fixture_put16(b, 8, 8192)
    val () = fixture_put16(b, 10, 8192)
    val () = fixture_put16(b, 12, 61440)
    val () = fixture_put16(b, 14, 24576)
    val ok =
        case+ read_component(b, 16) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) => let
                val @(x, y) = glyph_matrix_point(c.matrix, 2.0, 4.0)
            in
                x = 0.0 andalso y = 7.0
            end
    val () = buf_free(b)
in
    if ok then 0 else 1
end

fun invalid_component{l:nat}(flags: int, size: int(l)): int = let
    val b = component_bytes(flags, 0, 0)
    val ok =
        case+ read_component(b, size) of
        | ~InvalidComponent() => true
        | ~ParsedComponent(c) => false
    val () = buf_free(b)
in
    if ok then 0 else 1
end

fun run(): int = let
    val points = unsigned_points() + unsigned_bytes() + signed_bytes()
    val transforms =
        transformed_offset(2059, ~90.0, 70.0)
            + transformed_offset(4107, ~190.0, 120.0)
            + transformed_offset(11, ~190.0, 120.0)
            + off_diagonal()
    val invalid = invalid_component(75, 16) + invalid_component(131, 15) + invalid_component(3, 7)
    val () = println!(
        "event=component_conformance point_errors=",
        points,
        " transform_errors=",
        transforms,
        " invalid_errors=",
        invalid
    )
in
    points + transforms + invalid
end

implement main0() = if igt(run(), 0) then exit(1) else ()

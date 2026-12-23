#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "os/fs.sats"
staload "os/cstr.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "font/resources/font_fixture.sats"
#include "./../../support/test_fill.hats"

fun component_bytes(flags: int, a: int, c: int): Buf = let
    val b = buf_make(16)
    val () = fixture_put16(b, 0, flags)
    val () = fixture_put16(b, 2, 1)
    val () = fixture_put16(b, 4, a)
    val () = fixture_put16(b, 6, c)
    val () = test_fill(b)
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

(* A uniform scale of 0.5 with scaled offsets: FreeType's 16.16 entry (the F2Dot14 word times 4)
   on the diagonal, the record marked scaled and its offset scaled. *)
fun scaled_offset(): int = let
    val b = component_bytes(2059, 100, 200)
    val () = fixture_put16(b, 8, 8192)
    val ok =
        case+ read_component(b, 10) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) => (
                case+ c.scale of
                | ComponentUnscaled() => false
                | ComponentScaled() => (
                        case+ c.placement.mode of
                        | UnscaledOffset() => false
                        | ScaledOffset() =>
                            ieq(c.matrix.xx, 32768)
                                andalso ieq(c.matrix.yy, 32768)
                                andalso ieq(c.matrix.xy, 0)
                                andalso ieq(c.matrix.yx, 0)
                                andalso ieq(c.placement.first, 100)
                                andalso ieq(c.placement.second, 200)
                    )
            )
    val () = buf_free(b)
in
    if ok then 0 else 1
end

(* The offset mode of a scaled record: scaled (1) only for SCALED_COMPONENT_OFFSET without
   UNSCALED_COMPONENT_OFFSET, FreeType's default otherwise unscaled (0). *)
fun offset_mode(flags: int, want: int): int = let
    val b = component_bytes(flags, 100, 200)
    val () = fixture_put16(b, 8, 8192)
    val got =
        case+ read_component(b, 10) of
        | ~InvalidComponent() => ~1
        | ~ParsedComponent(c) => (
                case+ c.placement.mode of
                | ScaledOffset() => 1
                | UnscaledOffset() => 0
            )
    val () = buf_free(b)
in
    if ieq(got, want) then 0 else 1
end

(* A record without a transform: unscaled, the identity. *)
fun unscaled_record(): int = let
    val b = component_bytes(3, 100, 200)
    val ok =
        case+ read_component(b, 8) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) => (
                case+ c.scale of
                | ComponentScaled() => false
                | ComponentUnscaled() =>
                    ieq(c.matrix.xx, 65536)
                        andalso ieq(c.matrix.yy, 65536)
                        andalso ieq(c.matrix.xy, 0)
                        andalso ieq(c.matrix.yx, 0)
            )
    val () = buf_free(b)
in
    if ok then 0 else 1
end

(* A 2x2 matrix: the words in the order xx, yx, xy, yy (0.5, 0.5, -0.25, 1.5). *)
fun off_diagonal(): int = let
    val b = component_bytes(131, 0, 0)
    val () = fixture_put16(b, 8, 8192)
    val () = fixture_put16(b, 10, 8192)
    val () = fixture_put16(b, 12, 61440)
    val () = fixture_put16(b, 14, 24576)
    val ok =
        case+ read_component(b, 16) of
        | ~InvalidComponent() => false
        | ~ParsedComponent(c) =>
            ieq(c.matrix.xx, 32768)
                andalso ieq(c.matrix.yx, 32768)
                andalso ieq(c.matrix.xy, ~16384)
                andalso ieq(c.matrix.yy, 98304)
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
        scaled_offset()
            + offset_mode(4107, 0)
            + offset_mode(11, 0)
            + offset_mode(2059, 1)
            + unscaled_record()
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

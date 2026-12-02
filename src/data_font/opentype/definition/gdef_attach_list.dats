#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"
staload "data_font/opentype/definition/gdef_attach.sats"

datavtype PointRead(m:int) =
      PointBound(m) of GdefAttachPointOf(m)
    | PointRejected(m) of OtError

(* The point descriptor that is not there: no span, no points. *)
fun vacant{m:nat}(): GdefAttachPointOf(m) = @{span = @{offset = 0, length = 0}, count = 0}

fun covered{n,m:nat | m <= n}(
    b: !BufN(n),
    s: OtSpan,
    child: OtChildOf(m),
    glyphs: int
): OtCoverageRead =
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)

(* An AttachPoint inside the image: its count word and the count point indices that follow it lie inside
   its span, which is what the descriptor records. *)
fun point_in{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    p: OtSpanAt(o, l)
): PointRead(m) =
    if p.length < 2 then
        PointRejected(ot_error(OtBounds(), p))
    else let
        val count = ot_u16n(b, p, 0)
    in
        if 2 + 2 * count > p.length then
            PointRejected(ot_error(OtBounds(), p))
        else
            PointBound(@{span = p, count = count})
    end

(* The offset words lie inside the span (4 + 4*count <= length), so each is a proven read. *)
fun point_at
    {n,m,o,l,c,i,r:nat | m <= n; o + l <= m; m <= SZ_MAX; 4 + 4 * c <= l; i < c; c <= 65535; r <= c}
(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    count: int(c),
    index: int(i),
    remaining: int(r)
): PointRead(m) = let
    val relative = ot_u16n(b, s, 4 + 2 * index)
    val child = ot_child_n{m,o,l}(s, relative, 4 + 2 * remaining)
in
    case+ child.kind of
    | ChildMissing() => PointRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => PointRejected(ot_error(OtBounds(), s))
    | ChildPresent() => point_in(b, len, child.span)
end

(* Descriptor index < count holds from the loop invariant index + r = count. *)
fun fill
    {n,m,o,l,c,i,r:nat | m <= n; o + l <= m; m <= SZ_MAX; 4 + 4 * c <= l; c <= 65535; i + r == c}
    {a:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    output: !arrayptr(GdefAttachPointOf(m), a, c),
    count: int(c),
    index: int(i)
): Option_vt(OtError) =
    if r = 0 then
        None_vt()
    else
        case+ point_at(b, len, s, count, index, r) of
        | ~PointRejected(e) => Some_vt(e)
        | ~PointBound(point) => let
                val () =
                    arrayptr_set_at<GdefAttachPointOf(m)>(output, g1int2uint_int_size(index), point)
            in
                fill(r - 1, b, len, s, output, count, index + 1)
            end

fun compile{n,m,o,l,c,t:nat | m <= n; o + l <= m; m <= SZ_MAX; 4 + 4 * c <= l; c <= 65535; t <= c}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    len: int(m),
    coverage: OtCoverageBoundOf(m, t)
): GdefAttachRead = let
    val output = mem_array_make_elt<GdefAttachPointOf(m)>(g1int2uint_int_size(count), vacant{m}())
in
    case+ fill(count, b, len, s, output, count, 0) of
    | ~None_vt() => GdefAttachAccepted(GdefAttachList(output, count, len, coverage))
    | ~Some_vt(e) => let
            val () = mem_array_free(output, i2sz(count))
        in
            GdefAttachRejected(e)
        end
end

(* A coverage that lists more glyphs than the table has descriptors cannot index them. *)
fun bind_coverage{n,m,o,l,c:nat | m <= n; o + l <= m; m <= SZ_MAX; 4 + 4 * c <= l; c <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(c),
    len: int(m),
    read: OtCoverageRead
): GdefAttachRead =
    case+ read of
    | ~CoverageRejected(e) => GdefAttachRejected(e)
    | ~CoverageAccepted(info) =>
        if info.total > count then
            GdefAttachRejected(ot_error(OtCoverageIndex(), s))
        else
            case+ ot_coverage_bind(len, info) of
            | ~None_vt() => GdefAttachRejected(ot_error(OtBounds(), s))
            | ~Some_vt(coverage) => compile(b, s, count, len, coverage)

fun parse_present{n,m,o,l:nat | m <= n; o + l <= m; m <= SZ_MAX}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    len: int(m),
    glyphs: int
): GdefAttachRead =
    if s.length < 4 then
        GdefAttachRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 2)
    in
        if 4 + 4 * count > s.length then
            GdefAttachRejected(ot_error(OtBounds(), s))
        else let
            val child = ot_child_n{m,o,l}(s, ot_u16n(b, s, 0), 4 + 4 * count)
            val read = covered{n,m}(b, s, child, glyphs)
        in
            bind_coverage(b, s, count, len, read)
        end
    end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GdefAttachRead = let
    val s = ot_span_lift(s0)
    val len = bufn_len(b)
in
    if ot_span_in(len, s) then
        parse_present(b, s, len, glyphs)
    else
        GdefAttachRejected(ot_error(OtBounds(), s0))
end

implement gdef_attach_parse{n}(b, h, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefAttachRejected(ot_error(OtGlyphDomain(), h.span))
    else
        case+ h.attach.kind of
        | ChildMissing() => GdefAttachAccepted(GdefAttachNone(bufn_len(b)))
        | ChildInvalid() => GdefAttachRejected(ot_error(OtBounds(), h.span))
        | ChildPresent() => parse_bound(b, h.attach.span, glyphs)

implement gdef_attach_count(attach) =
    case+ attach of
    | GdefAttachNone(image) => 0
    | GdefAttachList(points, count, image, coverage) => count

implement gdef_attach_image(attach) =
    case+ attach of
    | GdefAttachNone(image) => image
    | GdefAttachList(points, count, image, coverage) => image

(* The coverage was bound over at most count glyphs, so a slot it finds is a descriptor. *)
implement gdef_attach_point_at{nb,m}(b, attach, glyph) =
    case+ attach of
    | GdefAttachNone(image) => vacant{m}()
    | GdefAttachList(points, count, image, coverage) => let
            val @{found = found, at = i} = ot_coverage_slot_bound{nb,m}(b, coverage, glyph)
        in
            if found then
                arrayptr_get_at<GdefAttachPointOf(m)>(points, g1int2uint_int_size(i))
            else
                vacant{m}()
        end

(* The list was bound to image bytes: an image shorter than that cannot be read through its descriptors. *)
fun point_checked{n,m:nat}(
    b: !BufN(n),
    attach: !GdefAttachListOf(m),
    glyph: int
): GdefAttachPointOf(m) = let
    val image = gdef_attach_image(attach)
in
    if image <= bufn_len(b) then
        gdef_attach_point_at{n,m}(b, attach, glyph)
    else
        vacant{m}()
end

implement gdef_attach_point{n,m}(b, attach, glyph) = point_checked(b, attach, glyph)

implement gdef_attach_dispose(attach) =
    case+ attach of
    | ~GdefAttachNone(image) => ()
    | ~GdefAttachList(points, count, image, coverage) => mem_array_free(points, i2sz(count))

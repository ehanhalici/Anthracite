#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef GDEF_ATTACH_PARSE_BUFFER_INITIAL_BYTES = 1

staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/opentype/definition/gdef_attach_types.sats"
staload "data_font/opentype/definition/gdef_attach.sats"

fun covered{n:nat}(b: !BufN(n), s: OtSpan, child: OtChildOf(n), glyphs: int): OtCoverageRead =
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)

(* Descriptor index < count holds from the loop invariant index + n = count; the offset words lie
   inside the span (4 + 4*count <= length), so each is a proven read. *)
fun attach_point
    {n,o,l,c,count,i,m:nat | o + l <= n; i + m == count; 24 * count <= c; 4 + 4 * count <= l}
    .<m>.
(
    m: int(m),
    b: !BufN(n),
    s: OtSpanAt(o, l),
    output: !BufN(c),
    total: int(count),
    index: int(i),
    glyphs: int
): Option_vt(OtError) =
    if m = 0 then
        None_vt()
    else let
        val relative = ot_u16n(b, s, 4 + 2 * index)
        val child = ot_child_n{n,o,l}(s, relative, 4 + 2 * m)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), s))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
        | ChildPresent() => let
                val pointspan = child.span
            in
                if pointspan.length < 2 then
                    Some_vt(ot_error(OtBounds(), pointspan))
                else let
                    val count = ot_u16n(b, pointspan, 0)
                in
                    if 2 + 2 * count > pointspan.length then
                        Some_vt(ot_error(OtBounds(), pointspan))
                    else let
                        val () = bufn_set32(output, 6 * index, pointspan.offset)
                        val () = bufn_set32(output, 6 * index + 1, pointspan.length)
                        val () = bufn_set32(output, 6 * index + 2, count)
                    in
                        attach_point(m - 1, b, s, output, total, index + 1, glyphs)
                    end
                end
            end
    end

(* Storage for n descriptors; one spare byte keeps an empty table allocated. *)
fun descriptor_store{n:nat}(n: int(n)): [c:nat | 24 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(24 * n)

fun compile{n,o,l,count:nat | o + l <= n; 4 + 4 * count <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(count),
    glyphs: int,
    c: OtCoverageInfo
): GdefAttachRead = let
    val output = descriptor_store(count)
    val errors = attach_point(count, b, s, output, count, 0, glyphs)
in
    case+ errors of
    | ~None_vt() => GdefAttachAccepted(GdefAttachList(output, count, c))
    | ~Some_vt(e) => let
            val () = bufn_free(output)
        in
            GdefAttachRejected(e)
        end
end

fun parse_present{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): GdefAttachRead =
    if s.length < 4 then
        GdefAttachRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 2)
    in
        if 4 + 4 * count > s.length then
            GdefAttachRejected(ot_error(OtBounds(), s))
        else
            case+ covered(b, s, ot_child_n{n,o,l}(s, ot_u16n(b, s, 0), 4 + 4 * count), glyphs) of
            | ~CoverageRejected(e) => GdefAttachRejected(e)
            | ~CoverageAccepted(c) => compile(b, s, count, glyphs, c)
    end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GdefAttachRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_present(b, s, glyphs)
    else
        GdefAttachRejected(ot_error(OtBounds(), s0))
end

implement gdef_attach_parse{n}(b, h, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefAttachRejected(ot_error(OtGlyphDomain(), h.span))
    else
        case+ h.attach.kind of
        | ChildMissing() => GdefAttachAccepted(GdefAttachList(
                bufn_make(GDEF_ATTACH_PARSE_BUFFER_INITIAL_BYTES),
                0,
                @{span = @{offset = 0, length = 0}, encoding = OtList(), count = 0, total = 0}
            ))
        | ChildInvalid() => GdefAttachRejected(ot_error(OtBounds(), h.span))
        | ChildPresent() => parse_bound(b, h.attach.span, glyphs)

implement gdef_attach_count(attach) = let
    val+ GdefAttachList(descriptors, count, c) = attach
in
    count
end

fun point_at{c,n,i:nat | i < n; 24 * n <= c}(
    descriptors: !BufN(c),
    count: int(n),
    index: int(i)
): GdefAttachPoint = let
    val at = 6 * index
in
    @{
        span = @{offset = bufn_get32(descriptors, at), length = bufn_get32(descriptors, at + 1)},
        count = bufn_get32(descriptors, at + 2)
    }
end

fun empty_point(): GdefAttachPoint = @{span = @{offset = 0, length = 0}, count = 0}

implement gdef_attach_point{n}(b, attach, glyph) = let
    val+ GdefAttachList(descriptors, count, c) = attach
    val found = ot_coverage_index_n(b, c, glyph)
    (* The coverage was built over exactly count glyphs, so validated input never reaches the logged fallbacks. *)
in
    if not(found.found) then
        empty_point()
    else let
        val i = airlock_int(found.index)
    in
        if i < 0 then let
            val () = println!("event=gdef_attach status=rejected reason=index_negative")
        in
            empty_point()
        end else if i >= count then let
            val () = println!("event=gdef_attach status=rejected reason=index_outside_table")
        in
            empty_point()
        end else
            point_at(descriptors, count, i)
    end
end

implement gdef_attach_dispose(attach) = let
    val+ ~GdefAttachList(descriptors, count, c) = attach
in
    bufn_free(descriptors)
end

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef GDEF_CARETS_PARSE_BUFFER_INITIAL_BYTES = 1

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
fun lig_glyph
    {n,o,l,c,count,i,m:nat | o + l <= n; i + m == count; 28 * count <= c; 4 + 4 * count <= l}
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
        val relative = ot_u32n(b, s, 4 + 4 * index)
        val child = ot_child_n{n,o,l}(s, relative, 4 + 4 * m)
    in
        case+ child.kind of
        | ChildMissing() => Some_vt(ot_error(OtBounds(), s))
        | ChildInvalid() => Some_vt(ot_error(OtBounds(), s))
        | ChildPresent() => let
                val ligspan = child.span
            in
                if ligspan.length < 2 then
                    Some_vt(ot_error(OtBounds(), ligspan))
                else let
                    val count = ot_u16n(b, ligspan, 0)
                in
                    if 2 + 2 * count > ligspan.length then
                        Some_vt(ot_error(OtBounds(), ligspan))
                    else let
                        val () = bufn_set32(output, 7 * index, ligspan.offset)
                        val () = bufn_set32(output, 7 * index + 1, ligspan.length)
                        val () = bufn_set32(output, 7 * index + 2, count)
                    in
                        lig_glyph(m - 1, b, s, output, total, index + 1, glyphs)
                    end
                end
            end
    end

(* Storage for n descriptors; one spare byte keeps an empty table allocated. *)
fun descriptor_store{n:nat}(n: int(n)): [c:nat | 28 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(28 * n)

fun compile{n,o,l,count:nat | o + l <= n; 4 + 4 * count <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(count),
    glyphs: int,
    c: OtCoverageInfo
): GdefLigCaretsRead = let
    val output = descriptor_store(count)
    val errors = lig_glyph(count, b, s, output, count, 0, glyphs)
in
    case+ errors of
    | ~None_vt() => GdefLigCaretsAccepted(GdefLigCarets(output, count, c))
    | ~Some_vt(e) => let
            val () = bufn_free(output)
        in
            GdefLigCaretsRejected(e)
        end
end

fun parse_present{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int
): GdefLigCaretsRead =
    if s.length < 4 then
        GdefLigCaretsRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16n(b, s, 2)
    in
        if 4 + 4 * count > s.length then
            GdefLigCaretsRejected(ot_error(OtBounds(), s))
        else
            case+ covered(b, s, ot_child_n{n,o,l}(s, ot_u16n(b, s, 0), 6 + 4 * count), glyphs) of
            | ~CoverageRejected(e) => GdefLigCaretsRejected(e)
            | ~CoverageAccepted(c) => compile(b, s, count, glyphs, c)
    end

fun parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int): GdefLigCaretsRead = let
    val s = ot_span_lift(s0)
in
    if ot_span_in(bufn_len(b), s) then
        parse_present(b, s, glyphs)
    else
        GdefLigCaretsRejected(ot_error(OtBounds(), s0))
end

implement gdef_carets_parse{n}(b, h, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefLigCaretsRejected(ot_error(OtGlyphDomain(), h.span))
    else
        case+ h.carets.kind of
        | ChildMissing() => GdefLigCaretsAccepted(GdefLigCarets(
                bufn_make(GDEF_CARETS_PARSE_BUFFER_INITIAL_BYTES),
                0,
                @{span = @{offset = 0, length = 0}, encoding = OtList(), count = 0, total = 0}
            ))
        | ChildInvalid() => GdefLigCaretsRejected(ot_error(OtBounds(), h.span))
        | ChildPresent() => parse_bound(b, h.carets.span, glyphs)

implement gdef_carets_count(carets) = let
    val+ GdefLigCarets(descriptors, count, c) = carets
in
    count
end

fun lig_at{c,n,i:nat | i < n; 28 * n <= c}(
    descriptors: !BufN(c),
    count: int(n),
    index: int(i)
): GdefLigGlyph = let
    val at = 7 * index
in
    @{
        span = @{offset = bufn_get32(descriptors, at), length = bufn_get32(descriptors, at + 1)},
        carets = bufn_get32(descriptors, at + 2)
    }
end

fun empty_lig(): GdefLigGlyph = @{span = @{offset = 0, length = 0}, carets = 0}

(* The coverage was built over exactly count glyphs, so validated input never reaches the logged fallbacks. *)
implement gdef_carets_ligature{n}(b, carets, glyph) = let
    val+ GdefLigCarets(descriptors, count, c) = carets
    val found = ot_coverage_index_n(b, c, glyph)
in
    if not(found.found) then
        empty_lig()
    else let
        val i = airlock_int(found.index)
    in
        if i < 0 then let
            val () = println!("event=gdef_carets status=rejected reason=index_negative")
        in
            empty_lig()
        end else if i >= count then let
            val () = println!("event=gdef_carets status=rejected reason=index_outside_table")
        in
            empty_lig()
        end else
            lig_at(descriptors, count, i)
    end
end

fun caret_signed16(raw: int): int =
    if ige(raw, WORD16_SIGN_BIT) then
        isub(raw, WORD16_MODULUS)
    else
        raw

fun empty_caret(): GdefCaretValue =
    @{kind = CaretInvalid(), value = 0, device = @{offset = 0, length = 0}}

fun caret_unbound(): GdefCaretValue = let
    val () = println!("event=gdef_carets status=rejected reason=descriptor_outside_image")
in
    empty_caret()
end

fun caret_format{n,o,l:nat | o + l <= n}(b: !BufN(n), s: OtSpanAt(o, l)): GdefCaretValue =
    if s.length < 4 then
        empty_caret()
    else let
        val format = ot_u16n(b, s, 0)
    in
        case+ format of
        | 1 => @{
                kind = CaretCoordinate(),
                value = caret_signed16(ot_u16n(b, s, 2)),
                device = @{offset = 0, length = 0}
            }
        | 2 => @{
                kind = CaretContour(),
                value = ot_u16n(b, s, 2),
                device = @{offset = 0, length = 0}
            }
        | 3 =>
            if s.length < 6 then
                empty_caret()
            else let
                val relative = ot_u16n(b, s, 4)
            in
                if relative >= s.length then
                    empty_caret()
                else
                    @{
                        kind = CaretDevice(),
                        value = caret_signed16(ot_u16n(b, s, 2)),
                        device = @{offset = s.offset + relative, length = s.length - relative}
                    }
            end
        | _ => empty_caret()
    end

(* The ligature glyph's caret offsets lie inside its span (2 + 2*carets <= length) once bound. *)
fun caret_in{n,o,l:nat | o + l <= n}(
    b: !BufN(n),
    lig: OtSpanAt(o, l),
    carets: int,
    index: int
): GdefCaretValue = let
    val k = airlock_int(carets)
    val i = airlock_int(index)
in
    if k < 0 then
        caret_unbound()
    else if i < 0 then
        empty_caret()
    else if i >= k then
        empty_caret()
    else if 2 + 2 * k > lig.length then
        caret_unbound()
    else let
        val relative = ot_u16n(b, lig, 2 + 2 * i)
        val child = ot_child_n{n,o,l}(lig, relative, 2 + 2 * k)
    in
        case+ child.kind of
        | ChildMissing() => empty_caret()
        | ChildInvalid() => empty_caret()
        | ChildPresent() => caret_format(b, child.span)
    end
end

fun caret_value{n:nat}(b: !BufN(n), lig: GdefLigGlyph, index: int): GdefCaretValue = let
    val s = ot_span_lift(lig.span)
in
    if ot_span_in(bufn_len(b), s) then
        caret_in(b, s, lig.carets, index)
    else
        caret_unbound()
end

implement gdef_caret_value{n}(b, carets, lig, index) = caret_value(b, lig, index)

implement gdef_carets_dispose(carets) = let
    val+ ~GdefLigCarets(descriptors, count, c) = carets
in
    bufn_free(descriptors)
end

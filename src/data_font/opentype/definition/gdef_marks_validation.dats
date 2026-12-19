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
staload "data_font/opentype/definition/gdef_marks.sats"

datavtype SetRead(m:int) =
      SetBound(m) of OtCoverageBound(m)
    | SetRejected(m) of OtError

(* The set offsets lie inside the span (4 + 4*count <= length): each is a proven read. *)
fn coverage{n,o,l,c,i:nat | o + l <= n; o + l <= SZ_MAX; 4 + 4 * c <= l; i < c; c <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    index: int(i),
    count: int(c),
    glyphs: int
):<1> OtCoverageRead = let
    val child = ot_child_at{n,o,l}(s, ot_u32_at(b, s, 4 + 4 * index), 4 + 4 * count)
in
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)
end

(* Set i of the table bound to the first len bytes: the coverage is parsed, then its span and rows are
   proven inside the image once. A coverage the parse accepted always binds; one that does not is OtBounds. *)
fn bound_set{n,o,l,c,i,m:nat | o + l <= n; o + l <= SZ_MAX; 4 + 4 * c <= l; i < c; c <= 65535}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    index: int(i),
    count: int(c),
    glyphs: int,
    len: int(m)
):<1> SetRead(m) =
    case+ coverage(b, s, index, count, glyphs) of
    | ~CoverageRejected(e) => SetRejected(e)
    | ~CoverageAccepted(c) =>
        case+ ot_coverage_bind(len, c) of
        | ~None_vt() => SetRejected(ot_error(OtBounds(), s))
        | ~Some_vt(bound) => SetBound(bound)

fun fill
    {n,o,l,m:nat | o + l <= n; o + l <= SZ_MAX}
    {c,i,p:nat | 4 + 4 * c <= l; c > 0; c <= 65535; i <= c; c <= p}
    {a:addr}
    .<c-i>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    output: !arrayptr(OtCoverageBound(m), a, p),
    count: int(c),
    index: int(i),
    glyphs: int,
    len: int(m)
):<1> Option_vt(OtError) =
    if index >= count then
        None_vt()
    else
        case+ bound_set(b, s, index, count, glyphs, len) of
        | ~SetRejected(e) => Some_vt(e)
        | ~SetBound(c) => let
                val () = arrayptr_set_at<OtCoverageBound(m)>(output, g1int2uint_int_size(index), c)
            in
                fill(b, s, output, count, index + 1, glyphs, len)
            end

(* Set 0 seeds the storage (an element is needed to make the array); the rest are written in order. *)
fn compile_sets
    {n,o,l,k,m:nat | o + l <= n; o + l <= SZ_MAX; m <= n; 4 + 4 * k <= l; k > 0; k <= 65535}
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    count: int(k),
    glyphs: int,
    len: int(m)
):<1> GdefMarksBoundRead(n) =
    case+ bound_set(b, s, 0, count, glyphs, len) of
    | ~SetRejected(e) => GdefMarksBoundRejected(e)
    | ~SetBound(first) => let
            val output = mem_array_make_elt<OtCoverageBound(m)>(g1int2uint_int_size(count), first)
        in
            case+ fill(b, s, output, count, 1, glyphs, len) of
            | ~None_vt() => GdefMarksBoundAccepted(GdefMarkSets(output, count, len))
            | ~Some_vt(e) => let
                    val () = mem_array_free(output, i2sz(count))
                in
                    GdefMarksBoundRejected(e)
                end
        end

fn parse_present{n,o,l,m:nat | o + l <= n; o + l <= SZ_MAX; m <= n}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    glyphs: int,
    len: int(m)
):<1> GdefMarksBoundRead(n) =
    if s.length < 4 then
        GdefMarksBoundRejected(ot_error(OtBounds(), s))
    else if ot_u16_at(b, s, 0) != 1 then
        GdefMarksBoundRejected(ot_error(OtFormat(), s))
    else let
        val count = ot_u16_at(b, s, 2)
    in
        if 4 + 4 * count > s.length then
            GdefMarksBoundRejected(ot_error(OtBounds(), s))
        else if count = 0 then
            GdefMarksBoundAccepted(GdefEmptyMarks(len))
        else
            compile_sets(b, s, count, glyphs, len)
    end

(* The sets bound to the first len <= n bytes of the image; both public faces read through it. *)
fn marks_to{n,m:nat | m <= n}(
    b: !BufN(n),
    h: GdefHeaderInfoOf(n),
    glyphs: int,
    len: int(m)
):<1> GdefMarksBoundRead(n) = let
    val cap = bufn_capacity(b)
in
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefMarksBoundRejected(ot_error(OtGlyphDomain(), h.span))
    else let
        val sets = h.markSets
    in
        case+ sets.kind of
        | ChildMissing() => GdefMarksBoundAccepted(GdefNoMarks(len))
        | ChildInvalid() => GdefMarksBoundRejected(ot_error(OtBounds(), h.span))
        | ChildPresent() => parse_present(b, sets.span, glyphs, len)
    end
end

implement gdef_marks_parse_bound(b, h, glyphs) = marks_to(b, h, glyphs, bufn_capacity(b))

implement gdef_marks_parse_n(b, h, glyphs) =
    case+ marks_to(b, h, glyphs, bufn_len(b)) of
    | ~GdefMarksBoundRejected(e) => GdefMarksRejected(e)
    | ~GdefMarksBoundAccepted(sets) => GdefMarksAccepted(sets)

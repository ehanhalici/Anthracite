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

datavtype LigRead(m:int) =
      LigBound(m) of GdefLigGlyphOf(m)
    | LigRejected(m) of OtError

(* The LigGlyph that is not there: no span, no carets. *)
fn vacant{m:nat}():<> GdefLigGlyphOf(m) = @{span = @{offset = 0, length = 0}, carets = 0}

fn covered{n,m:nat | m <= n}(
    b: !BufN(n),
    s: OtSpan,
    child: OtChildOf(m),
    glyphs: int
):<1> OtCoverageRead =
    case+ child.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_coverage_parse_n(b, child.span, glyphs)

(* A LigGlyph inside the image: its count word and the count caret offsets that follow it lie inside its
   span, which is what the descriptor records. *)
fn lig_in{n,m,o,l:nat | m <= n; o + l <= m; o + l <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    p: OtSpanAt(o, l)
):<1> LigRead(m) =
    if p.length < 2 then
        LigRejected(ot_error(OtBounds(), p))
    else let
        val count = ot_u16_at(b, p, 0)
    in
        if 2 + 2 * count > p.length then
            LigRejected(ot_error(OtBounds(), p))
        else
            LigBound(@{span = p, carets = count})
    end

(* The offset words lie inside the span (4 + 4*count <= length), so each is a proven read. *)
fun lig_at
    {n,m,o,l,c,i,r:nat |
        m <= n;
        o + l <= m;
        o + l <= SZ_MAX;
        4 + 4 * c <= l;
        i < c;
        c <= 65535;
        r <= c
    }
(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    count: int(c),
    index: int(i),
    remaining: int(r)
):<1> LigRead(m) = let
    val relative = ot_u32_at(b, s, 4 + 4 * index)
    val child = ot_child_at{m,o,l}(s, relative, 4 + 4 * remaining)
in
    case+ child.kind of
    | ChildMissing() => LigRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => LigRejected(ot_error(OtBounds(), s))
    | ChildPresent() => lig_in(b, len, child.span)
end

(* Descriptor index < count holds from the loop invariant index + r = count. *)
fun fill
    {n,m,o,l,c,i,r:nat |
        m <= n;
        o + l <= m;
        o + l <= SZ_MAX;
        4 + 4 * c <= l;
        c <= 65535;
        i + r == c
    }
    {a:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    output: !arrayptr(GdefLigGlyphOf(m), a, c),
    count: int(c),
    index: int(i)
):<1> Option_vt(OtError) =
    if r = 0 then
        None_vt()
    else
        case+ lig_at(b, len, s, count, index, r) of
        | ~LigRejected(e) => Some_vt(e)
        | ~LigBound(lig) => let
                val () = arrayptr_set_at<GdefLigGlyphOf(m)>(output, g1int2uint_int_size(index), lig)
            in
                fill(r - 1, b, len, s, output, count, index + 1)
            end

fn compile
    {n,m,o,l,c,t:nat | m <= n; o + l <= m; o + l <= SZ_MAX; 4 + 4 * c <= l; c <= 65535; t <= c}
(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    count: int(c),
    coverage: OtCoverageBoundOf(m, t)
):<1> GdefLigCaretsRead = let
    val cap = bufn_capacity(b)
    val output = mem_array_make_elt<GdefLigGlyphOf(m)>(g1int2uint_int_size(count), vacant{m}())
in
    case+ fill(count, b, len, s, output, count, 0) of
    | ~None_vt() => GdefLigCaretsAccepted(GdefLigCarets(output, count, len, coverage))
    | ~Some_vt(e) => let
            val () = mem_array_free(output, i2sz(count))
        in
            GdefLigCaretsRejected(e)
        end
end

(* A coverage that lists more glyphs than the table has descriptors cannot index them. *)
fn bind_coverage{n,m,o,l,c:nat | m <= n; o + l <= m; o + l <= SZ_MAX; 4 + 4 * c <= l; c <= 65535}(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    count: int(c),
    read: OtCoverageRead
):<1> GdefLigCaretsRead =
    case+ read of
    | ~CoverageRejected(e) => GdefLigCaretsRejected(e)
    | ~CoverageAccepted(info) =>
        if info.total > count then
            GdefLigCaretsRejected(ot_error(OtCoverageIndex(), s))
        else
            case+ ot_coverage_bind(len, info) of
            | ~None_vt() => GdefLigCaretsRejected(ot_error(OtBounds(), s))
            | ~Some_vt(coverage) => compile(b, len, s, count, coverage)

fn parse_present{n,m,o,l:nat | m <= n; o + l <= m; o + l <= SZ_MAX}(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l),
    glyphs: int
):<1> GdefLigCaretsRead =
    if s.length < 4 then
        GdefLigCaretsRejected(ot_error(OtBounds(), s))
    else let
        val count = ot_u16_at(b, s, 2)
    in
        if 4 + 4 * count > s.length then
            GdefLigCaretsRejected(ot_error(OtBounds(), s))
        else let
            val child = ot_child_at{m,o,l}(s, ot_u16_at(b, s, 0), 6 + 4 * count)
            val read = covered{n,m}(b, s, child, glyphs)
        in
            bind_coverage(b, len, s, count, read)
        end
    end

fn parse_bound{n:nat}(b: !BufN(n), s0: OtSpan, glyphs: int):<1> GdefLigCaretsRead = let
    val s = ot_span_lift(s0)
    val len = bufn_len(b)
in
    if ot_span_in(len, s) then
        parse_present(b, len, s, glyphs)
    else
        GdefLigCaretsRejected(ot_error(OtBounds(), s0))
end

implement gdef_carets_parse{n}(b, h, glyphs) =
    if not(ot_glyph_domain_valid(glyphs)) then
        GdefLigCaretsRejected(ot_error(OtGlyphDomain(), h.span))
    else
        case+ h.carets.kind of
        | ChildMissing() => GdefLigCaretsAccepted(GdefCaretsNone(bufn_len(b)))
        | ChildInvalid() => GdefLigCaretsRejected(ot_error(OtBounds(), h.span))
        | ChildPresent() => parse_bound(b, h.carets.span, glyphs)

implement gdef_carets_count(carets) =
    case+ carets of
    | GdefCaretsNone(image) => 0
    | GdefLigCarets(ligs, count, image, coverage) => count

implement gdef_carets_image(carets) =
    case+ carets of
    | GdefCaretsNone(image) => image
    | GdefLigCarets(ligs, count, image, coverage) => image

(* The coverage was bound over at most count glyphs, so a slot it finds is a descriptor. *)
implement gdef_carets_ligature_at{nb,m}(b, carets, glyph) =
    case+ carets of
    | GdefCaretsNone(image) => vacant{m}()
    | GdefLigCarets(ligs, count, image, coverage) => let
            val @{found = found, at = i} = ot_coverage_slot_bound{nb,m}(b, coverage, glyph)
        in
            if found then
                arrayptr_get_at<GdefLigGlyphOf(m)>(ligs, g1int2uint_int_size(i))
            else
                vacant{m}()
        end

(* A signed 16-bit design coordinate from its unsigned word. *)
fn caret_signed16{r:nat | r <= 65535}(raw: int(r)):<> [v:int | v >= ~32768; v <= 32767] int(v) =
    if raw >= WORD16_SIGN_BIT then
        raw - WORD16_MODULUS
    else
        raw

fn empty_caret():<> GdefCaretValue =
    @{kind = CaretInvalid(), value = 0, device = @{offset = 0, length = 0}}

(* A Device correction after the coordinate: its table starts inside the span, at relative. *)
fn caret_device{n,m,o,l:nat | m <= n; m <= SZ_MAX; o + l <= m}(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l)
):<1> GdefCaretValue =
    if s.length < 6 then
        empty_caret()
    else let
        val relative = ot_u16_at(b, s, 4)
    in
        if relative >= s.length then
            empty_caret()
        else
            @{
                kind = CaretDevice(),
                value = caret_signed16(ot_u16_at(b, s, 2)),
                device = @{offset = s.offset + relative, length = s.length - relative}
            }
    end

fn caret_format{n,m,o,l:nat | m <= n; m <= SZ_MAX; o + l <= m}(
    b: !BufN(n),
    len: int(m),
    s: OtSpanAt(o, l)
):<1> GdefCaretValue =
    if s.length < 4 then
        empty_caret()
    else let
        val format = ot_u16_at(b, s, 0)
    in
        case+ format of
        | 1 => @{
                kind = CaretCoordinate(),
                value = caret_signed16(ot_u16_at(b, s, 2)),
                device = @{offset = 0, length = 0}
            }
        | 2 => @{
                kind = CaretContour(),
                value = ot_u16_at(b, s, 2),
                device = @{offset = 0, length = 0}
            }
        | 3 => caret_device(b, len, s)
        | _ => empty_caret()
    end

(* The ligature glyph's caret offsets lie inside its span (2 + 2*carets <= length) since it was bound. *)
fn caret_in{n,m,o,l,k,i:nat | m <= n; m <= SZ_MAX; o + l <= m; 2 + 2 * k <= l; i < k}(
    b: !BufN(n),
    len: int(m),
    lig: OtSpanAt(o, l),
    carets: int(k),
    index: int(i)
):<1> GdefCaretValue = let
    val relative = ot_u16_at(b, lig, 2 + 2 * index)
    val child = ot_child_at{m,o,l}(lig, relative, 2 + 2 * carets)
in
    case+ child.kind of
    | ChildMissing() => empty_caret()
    | ChildInvalid() => empty_caret()
    | ChildPresent() => caret_format(b, len, child.span)
end

implement gdef_caret_value_at{nb,m}{i}(b, carets, lig, index) = let
    val image = gdef_carets_image(carets)
    val @{span = s, carets = k} = lig
in
    if index < 0 then
        empty_caret()
    else if index >= k then
        empty_caret()
    else
        caret_in(b, image, s, k, index)
end

implement gdef_carets_dispose(carets) =
    case+ carets of
    | ~GdefCaretsNone(image) => ()
    | ~GdefLigCarets(ligs, count, image, coverage) => mem_array_free(ligs, i2sz(count))

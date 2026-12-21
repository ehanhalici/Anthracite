#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_pair_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_pair_work.sats"

(* n rows of y bytes fit in x bytes when n is at most the quotient: the product is below x. *)
prfn rows_bound{x,y,n:nat | 1 <= y; n <= ndiv(x,y)}{p:int}(pf: MUL(n, y, p)): [p <= x] void = let
    prval [q:int,r:int] pdm = divmod_istot{x,y}()
    prval () = divmod_mul_elim(pdm)
    prval pq = divmod_elim(pdm)
    prval [d:int] pd = mul_istot{q - n,y}()
    prval () = mul_nat_nat_nat(pd)
    prval pall = mul_distribute2(pd, pf)
    prval () = mul_isfun(pall, pq)
in
end

(* A record of s >= 1 bytes per class2 value: the row is at least the class2 count. *)
prfn row_ge{m,s,r:nat | 1 <= s}(pr: MUL(m, s, r)): [m <= r] void = let
    prval [e:int] pe = mul_istot{m,s - 1}()
    prval () = mul_nat_nat_nat(pe)
    prval p1 = mul_make{m,1}()
    prval pall = mul_distribute(pe, p1)
    prval () = mul_isfun(pall, pr)
in
end

(* The cells (class1 * class2) are no more than the bytes of the rows (class1 * row). *)
prfn cells_le{n,m,r,p,q:nat | m <= r}(pp: MUL(n, r, p), pq: MUL(n, m, q)): [q <= p] void = let
    prval [e:int] pe = mul_istot{n,r - m}()
    prval () = mul_nat_nat_nat(pe)
    prval pall = mul_distribute(pe, pq)
    prval () = mul_isfun(pall, pp)
in
end

fn class_at{n,o,l,fd,f:nat | o + l <= n; o + l <= SZ_MAX; fd + 2 <= l}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    field: int(fd),
    floor: int(f),
    glyphs: OtGlyphCount
):<1> OtClassRead = let
    val child = ot_child_at{n,o,l}(s, ot_u16_at(b, s, field), floor)
in
    case+ child.kind of
    | ChildMissing() => ClassRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => ClassRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_classdef_parse_n(b, child.span, glyphs)
end

fun second
    {n,m,o,l,t,x,y,q,fl:nat |
        m <= n;
        o + l <= n;
        o + l <= SZ_MAX;
        16 <= l;
        16 <= fl;
        fl <= l;
        q + 16 <= l;
        x <= 16;
        y <= 16
    }
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(m, t),
    f: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount,
    floor: int(fl),
    cells: int(q),
    first: OtClassInfo
):<1> GposPairBoundRead(m) =
    case+ class_at(b, s, 10, floor, glyphs) of
    | ~ClassRejected(e) => PairBoundRejected(e)
    | ~ClassAccepted(next) => let
            val n = ot_u16_at(b, s, 12)
            and m = ot_u16_at(b, s, 14)
        in
            if first.maximum >= n orelse next.maximum >= m then
                PairBoundRejected(ot_error(OtReference(), s))
            else
                (* The class definitions are bound to the image once, here. *)
                case+ ot_classdef_bind(image, first) of
                | ~None_vt() => PairBoundRejected(ot_error(OtBounds(), s))
                | ~Some_vt(fb) =>
                    case+ ot_classdef_bind(image, next) of
                    | ~None_vt() => PairBoundRejected(ot_error(OtBounds(), s))
                    | ~Some_vt(nb2) => gpos_pair_matrix(
                            b,
                            s,
                            @{
                                span = s,
                                coverage = c,
                                formats = f,
                                firstClass = fb,
                                secondClass = nb2,
                                firstCount = n,
                                secondCount = m,
                                glyphs = glyphs
                            },
                            f,
                            cells,
                            floor
                        )
        end

fun first
    {n,m,o,l,t,x,y,q,fl:nat |
        m <= n;
        o + l <= n;
        o + l <= SZ_MAX;
        16 <= l;
        16 <= fl;
        fl <= l;
        q + 16 <= l;
        x <= 16;
        y <= 16
    }
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    c: OtCoverageBoundOf(m, t),
    f: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount,
    floor: int(fl),
    cells: int(q)
):<1> GposPairBoundRead(m) =
    case+ class_at(b, s, 8, floor, glyphs) of
    | ~ClassRejected(e) => PairBoundRejected(e)
    | ~ClassAccepted(one) => second(b, image, s, c, f, glyphs, floor, cells, one)

fun covered
    {n,m,o,l,x,y,q,fl:nat |
        m <= n;
        o + l <= n;
        o + l <= SZ_MAX;
        16 <= l;
        16 <= fl;
        fl <= l;
        q + 16 <= l;
        x <= 16;
        y <= 16
    }
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    f: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount,
    floor: int(fl),
    cells: int(q)
):<1> GposPairBoundRead(m) =
    case+ gpos_pair_coverage(b, s, floor, glyphs) of
    | ~CoverageRejected(e) => PairBoundRejected(e)
    | ~CoverageAccepted(c0) =>
        case+ ot_coverage_bind(image, c0) of
        | ~None_vt() => PairBoundRejected(ot_error(OtBounds(), s))
        | ~Some_vt(c) => first(b, image, s, c, f, glyphs, floor, cells)

(* A record has bytes: the class1 rows of class2 records end at 16 + class1 * row, which the table
   must hold; the cells are class1 * class2 and no more than those bytes. *)
fun rows
    {n,m,o,l,x,y,a,c:nat |
        m <= n;
        o + l <= n;
        o + l <= SZ_MAX;
        16 <= l;
        x <= 16;
        y <= 16;
        a <= 65535;
        c <= 65535;
        1 <= a;
        1 <= c;
        1 <= x + y
    }
(
    b: !BufN(n),
    image: int(m),
    s: OtSpanAt(o, l),
    f: GposPairFormatOf(x, y),
    glyphs: OtGlyphCount,
    class1: int(a),
    class2: int(c)
):<1> GposPairBoundRead(m) = let
    val [r:int] (pfr | row) = arith_mul_bounded{65535,32}(class2, f.stride)
    prval () = mul_pos_pos_pos(pfr)
in
    if class1 > (s.length - 16) / row then
        PairBoundRejected(ot_error(OtBounds(), s))
    else let
        prval pfp = mul_make{a,r}()
        prval () = rows_bound{l - 16,r,a}(pfp)
        prval () = mul_nat_nat_nat(pfp)
        prval pfq = mul_make{a,c}()
        prval () = mul_nat_nat_nat(pfq)
        prval () = row_ge(pfr)
        prval () = cells_le(pfp, pfq)
        val cells = class1 * class2
        val floor = 16 + class1 * row
    in
        covered(b, image, s, f, glyphs, floor, cells)
    end
end

implement gpos_pair_classes{n,m,o,l,x,y}(b, image, s, glyphs, f) =
    if s.length < 16 then
        PairBoundRejected(ot_error(OtBounds(), s))
    else let
        val class1 = ot_u16_at(b, s, 12)
        and class2 = ot_u16_at(b, s, 14)
    in
        if class1 = 0 then
            PairBoundRejected(ot_error(OtFormat(), s))
        else if class2 = 0 then
            PairBoundRejected(ot_error(OtFormat(), s))
        else if f.stride = 0 then
            covered(b, image, s, f, glyphs, 16, 0)
        else
            rows(b, image, s, f, glyphs, class1, class2)
    end

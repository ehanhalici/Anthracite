#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/coverage/ot_cov_cache_types.sats"
staload "data_font/opentype/coverage/ot_cov_cache.sats"
staload "data_font/opentype/coverage/ot_cov_cache_work.sats"

(* The offset word of the target lies inside the span (field + 2 <= length): a proven read. *)
fun child{n,c,i:nat | 4 * i + 4 <= c}(
    b: !BufN(n),
    s0: OtSpan,
    fields: !BufN(c),
    index: int(i),
    floor: int
): OtChild = let
    val s = ot_span_lift(s0)
    val field = bufn_get32(fields, index)
in
    if not(ot_span_in(bufn_len(b), s)) then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else if field < 0 then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else if field > s.length - 2 then
        @{kind = ChildInvalid(), span = @{offset = 0, length = 0}}
    else
        ot_optional_child(s0, ot_u16n(b, s, field), floor)
end

fun parse_target{n:nat}(
    b: !BufN(n),
    s: OtSpan,
    target: OtChild,
    glyphs: int,
    remaining: &int >> _
): OtCoverageRead =
    case+ target.kind of
    | ChildMissing() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildInvalid() => CoverageRejected(ot_error(OtBounds(), s))
    | ChildPresent() => ot_cov_cache_parse_child_in(b, target, glyphs, remaining)

fun fill{n,i,k,c:nat | i <= k; k <= SZ_MAX; 4 * k <= c} .<k-i>. (
    b: !BufN(n),
    s: OtSpan,
    fields: !BufN(c),
    floor: int,
    glyphs: int,
    cache: OtCoverageCache(n, k, i),
    remaining: &int >> _
): OtCoverageCacheReadOf(n) = let
    val count = ot_cov_cache_count(cache)
    val index = ot_cov_cache_filled(cache)
in
    if index = count then
        CoverageCacheBoundAccepted(cache)
    else let
        val target = child(b, s, fields, index, floor)
    in
        case+ parse_target(b, s, target, glyphs, remaining) of
        | ~CoverageRejected(e) => let
                val () = ot_cov_cache_dispose(cache)
            in
                CoverageCacheBoundRejected(e)
            end
        | ~CoverageAccepted(c) => (
                case+ ot_coverage_bind(bufn_capacity(b), c) of
                | ~None_vt() => let
                        val () = ot_cov_cache_dispose(cache)
                    in
                        CoverageCacheBoundRejected(ot_error(OtBounds(), s))
                    end
                | ~Some_vt(cb) =>
                    fill(b, s, fields, floor, glyphs, ot_cov_cache_append(cache, cb), remaining)
            )
    end
end

(* The fields the font lists are 4 bytes each (a whole number of them), the span and the floor lie
   inside the image: otherwise the table is rejected before any coverage is parsed. *)
fun read_in{n,c:nat}(
    b: !BufN(n),
    s: OtSpan,
    fields: !BufN(c),
    floor: int,
    glyphs: int
): OtCoverageCacheReadOf(n) = let
    val len = bufn_len(fields)
in
    if not(ot_span_in(bufn_len(b), ot_span_lift(s)))
        orelse len % 4 <> 0
        orelse floor < 0
        orelse floor > s.length
    then
        CoverageCacheBoundRejected(ot_error(OtBounds(), s))
    else if not(ot_glyph_domain_valid(glyphs)) then
        CoverageCacheBoundRejected(ot_error(OtGlyphDomain(), s))
    else let
        var remaining: int = OT_WORK_BUDGET
    in
        fill(b, s, fields, floor, glyphs, ot_cov_cache_make{n}(len / 4), remaining)
    end
end

implement ot_cov_cache_read_n{n}(b, s, fields, floor, glyphs) = let
    val () = buf_index_var(fields)
    val read = read_in(b, s, fields, floor, glyphs)
    val () = buf_unindex_var(fields)
in
    read
end

implement ot_cov_cache_read(b, s, fields, floor, glyphs) = let
    val () = buf_index_borrow(b)
    val r = ot_cov_cache_read_n(b, s, fields, floor, glyphs)
    val () = buf_unindex_borrow(b)
in
    (
        case+ r of
        | ~CoverageCacheBoundRejected(e) => CoverageCacheRejected(e)
        | ~CoverageCacheBoundAccepted(cache) => CoverageCacheAccepted(cache)
    )
end

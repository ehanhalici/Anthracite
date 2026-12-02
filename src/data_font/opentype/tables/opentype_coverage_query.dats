#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

(* Binary search over the rows [lo, hi): the rows lie inside the span (h + stride*count <= l) and
   the span inside the first SZ_MAX bytes, so each probe is a proven read. *)
fun list_index
    {n,o,l,h,c:nat | o + l <= n; o + l <= SZ_MAX; h + 2 * c <= l}
    {g:int}
    {lo,hi:nat | lo <= hi; hi <= c}
    .<hi-lo>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    gid: int(g),
    lo: int(lo),
    hi: int(hi)
): OtIndexOf =
    if lo >= hi then
        OT_INDEX_MISS
    else let
        val mid = ot_midpoint_at(lo, hi)
        val value = ot_u16_at(b, s, head + 2 * mid)
    in
        if gid < value then
            list_index(b, s, head, count, gid, lo, mid)
        else if gid > value then
            list_index(b, s, head, count, gid, mid + 1, hi)
        else
            @{found = true, index = mid}
    end

fun range_index
    {n,o,l,h,c:nat | o + l <= n; o + l <= SZ_MAX; h + 6 * c <= l}
    {g:int}
    {lo,hi:nat | lo <= hi; hi <= c}
    .<hi-lo>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    gid: int(g),
    lo: int(lo),
    hi: int(hi)
): OtIndexOf =
    if lo >= hi then
        OT_INDEX_MISS
    else let
        val mid = ot_midpoint_at(lo, hi)
        (* The row's words are read here, not through a returned record: this is the hot probe. *)
        val at = head + 6 * mid
        val first = ot_u16_at(b, s, at)
    in
        if gid < first then
            range_index(b, s, head, count, gid, lo, mid)
        else if gid > ot_u16_at(b, s, at + 2) then
            range_index(b, s, head, count, gid, mid + 1, hi)
        else
            @{found = true, index = ot_u16_at(b, s, at + 4) + (gid - first)}
    end

(* The lookup of a bound coverage: every probe is a proven read of an image of n >= m bytes, and a
   coverage with no rows (the vacant one, or the encoding that is not stored) is a miss by its
   empty search range. *)
implement ot_coverage_index_bound_at{n,m}(b, c, gid) =
    case+ c.encoding of
    | OtList() => list_index(b, c.span, c.head, c.list, gid, 0, c.list)
    | OtRanges() => range_index(b, c.span, c.head, c.ranges, gid, 0, c.ranges)

(* The face for callers whose glyph carries no index: it is lifted at this entry. *)
implement ot_coverage_index_bound{n,m}(b, c, glyph) =
    ot_coverage_index_bound_at{n,m}(b, c, airlock_int(glyph))

(* The slot is below the total by the parse: a list slot is a probe below the count, a range slot
   is the validated running total. A row of a range that a font states past the total is a miss,
   never an index of a table: the rows are bytes of the image, which the type cannot bound. *)
fun slot_of_bound{m,t:nat}(r: OtIndexOf, c: OtCoverageBoundOf(m, t)): OtSlotOf(t) =
    if r.found then (
        if r.index < c.total then
            @{found = true, at = r.index}
        else
            OT_SLOT_MISS
    ) else
        OT_SLOT_MISS

implement ot_coverage_slot_bound{n,m}{t}(b, c, gid) =
    slot_of_bound{m,t}(ot_coverage_index_bound{n,m}(b, c, gid), c)

implement ot_coverage_vacant{m}() =
    @{
        span = @{offset = 0, length = 0},
        head = 0,
        encoding = OtList(),
        list = 0,
        ranges = 0,
        total = 0
    }

(* The unbound faces take a stored descriptor whose span is plain numbers: the gate lifts it once
   and tests it against the image (the count is a uint16 by its type). A descriptor of a validated coverage of this image
   always passes; one that does not is logged and is a miss, never a read outside its rows. *)
fun unbound(): OtIndexOf = let
    val () = println!("event=coverage status=rejected reason=descriptor_outside_image")
in
    OT_INDEX_MISS
end

fun index_rows{n,o,l,k:nat | o + l <= n; o + l <= SZ_MAX; k <= 65535}{g:int}(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    encoding: OtEncoding,
    k: int(k),
    gid: int(g)
): OtIndexOf =
    case+ encoding of
    | OtList() =>
        if 4 + 2 * k <= s.length then
            list_index(b, s, 4, k, gid, 0, k)
        else
            unbound()
    | OtRanges() =>
        if 4 + 6 * k <= s.length then
            range_index(b, s, 4, k, gid, 0, k)
        else
            unbound()

implement ot_coverage_index_n(b, c, glyph) = let
    val s = ot_span_lift(c.span)
    val m = bufn_len(b)
    val gid = airlock_int(glyph)
in
    if ot_span_in(m, s) then
        index_rows(b, s, c.encoding, c.count, gid)
    else
        unbound()
end

(* The slot is below the total by the parse: a list slot is a probe below the count, a range slot
   is the validated running total. A slot outside it is answered as a miss, never indexed. *)
fun slot_of{t:nat}(r: OtIndexOf, c: OtCoverageInfoOf(t)): OtSlotOf(t) =
    if r.found then (
        if r.index < c.total then
            @{found = true, at = r.index}
        else
            OT_SLOT_MISS
    ) else
        OT_SLOT_MISS

implement ot_coverage_slot_n(b, c, gid) = slot_of(ot_coverage_index_n(b, c, gid), c)

(* A descriptor bound to the first m bytes: its span inside them (and inside the first SZ_MAX
   bytes), its count a uint16 (a parse never stores another), its rows inside its span. *)
fun bind_rows{m,t:nat}{o,l,k:nat | o + l <= m; o + l <= SZ_MAX; k <= 65535}(
    s: OtSpanAt(o, l),
    encoding: OtEncoding,
    k: int(k),
    total: int(t)
): Option_vt(OtCoverageBoundOf(m, t)) =
    case+ encoding of
    | OtList() =>
        if 4 + 2 * k <= s.length then
            Some_vt(@{span = s, head = 4, encoding = OtList(), list = k, ranges = 0, total = total})
        else
            None_vt()
    | OtRanges() =>
        if 4 + 6 * k <= s.length then
            Some_vt(@{
                span = s,
                head = 4,
                encoding = OtRanges(),
                list = 0,
                ranges = k,
                total = total
            })
        else
            None_vt()

implement ot_coverage_bind{m}{t}(m, c) = let
    val s = ot_span_lift(c.span)
in
    if m > SZ_MAX_VALUE then
        None_vt()
    else if ot_span_in(m, s) then
        bind_rows{m,t}(s, c.encoding, c.count, c.total)
    else
        None_vt()
end

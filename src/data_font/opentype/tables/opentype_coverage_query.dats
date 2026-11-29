#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

(* Binary search over the rows [lo, hi): the rows lie inside the span (4 + stride*count <= l),
   so each probe is a proven read. *)
fun list_index
    {n,o,l,h,c:nat | o + l <= n; h + 2 * c <= l}
    {lo,hi:nat | lo <= hi; hi <= c}
    .<hi-lo>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    gid: int,
    lo: int(lo),
    hi: int(hi)
): int =
    if lo >= hi then
        ~1
    else let
        val mid = ot_midpoint(lo, hi)
        val value = ot_u16n(b, s, head + 2 * mid)
    in
        if ilt(gid, value) then
            list_index(b, s, head, count, gid, lo, mid)
        else if igt(gid, value) then
            list_index(b, s, head, count, gid, mid + 1, hi)
        else
            mid
    end

fun range_index
    {n,o,l,h,c:nat | o + l <= n; h + 6 * c <= l}
    {lo,hi:nat | lo <= hi; hi <= c}
    .<hi-lo>.
(
    b: !BufN(n),
    s: OtSpanAt(o, l),
    head: int(h),
    count: int(c),
    gid: int,
    lo: int(lo),
    hi: int(hi)
): int =
    if lo >= hi then
        ~1
    else let
        val mid = ot_midpoint(lo, hi)
        (* The row's words are read here, not through a returned record: this is the hot probe. *)
        val at = head + 6 * mid
        val first = ot_u16n(b, s, at)
    in
        if ilt(gid, first) then
            range_index(b, s, head, count, gid, lo, mid)
        else if igt(gid, ot_u16n(b, s, at + 2)) then
            range_index(b, s, head, count, gid, mid + 1, hi)
        else
            iadd(ot_u16n(b, s, at + 4), isub(gid, first))
    end

(* The descriptor is bound to the image once: its span inside the bytes and its rows inside
   its span. A validated coverage of this image always binds; one that does not is logged
   and answers a miss, never a read outside its rows. *)
fun unbound(): int = let
    val () = println!("event=coverage status=rejected reason=descriptor_outside_image")
in
    ~1
end

fun index_of{n:nat}(b: !BufN(n), c: OtCoverageInfo, gid: int): int = let
    val s = ot_span_lift(c.span)
    val k = airlock_int(c.count)
in
    if not(ot_span_in(bufn_len(b), s)) then
        unbound()
    else if k < 0 then
        unbound()
    else
        case+ c.encoding of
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
end

fun index_result(index: int): OtIndex =
    @{found = ige(index, 0), index = if ige(index, 0) then index else 0}

implement ot_coverage_index_n(b, c, gid) = index_result(index_of(b, c, gid))

(* The slot is below the total by the parse: a list slot is a probe below the count, a range slot
   is the validated running total. A slot outside it is answered as a miss, never indexed. *)
fun slot_of{t:nat}(index: int, c: OtCoverageInfoOf(t)): OtSlotOf(t) = let
    val i = airlock_int(index)
in
    if i >= 0 then (
        if i < c.total then
            @{found = true, at = i}
        else
            @{found = false, at = 0}
    ) else
        @{found = false, at = 0}
end

implement ot_coverage_slot_n(b, c, gid) = slot_of(index_of(b, c, gid), c)

(* A bound coverage: the span and rows were proven inside the image when it was bound, so the
   probes are proven reads with no comparison against the image. *)
implement ot_coverage_bind{m}{t}(m, c) = let
    val s = ot_span_lift(c.span)
    val k = airlock_int(c.count)
in
    if not(ot_span_in(m, s)) then
        None_vt()
    else if k < 0 then
        None_vt()
    else
        case+ c.encoding of
        | OtList() =>
            if 4 + 2 * k <= s.length then
                Some_vt(@{
                    span = s,
                    head = 4,
                    encoding = OtList(),
                    list = k,
                    ranges = 0,
                    total = c.total
                })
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
                    total = c.total
                })
            else
                None_vt()
end

implement ot_coverage_vacant{m}() =
    @{
        span = @{offset = 0, length = 0},
        head = 0,
        encoding = OtList(),
        list = 0,
        ranges = 0,
        total = 0
    }

implement ot_coverage_index_bound{n,m}(b, c, gid) =
    index_result(
        case+ c.encoding of
        | OtList() =>
            if c.list > 0 then
                list_index(b, c.span, 4, c.list, gid, 0, c.list)
            else
                ~1
        | OtRanges() =>
            if c.ranges > 0 then
                range_index(b, c.span, 4, c.ranges, gid, 0, c.ranges)
            else
                ~1
    )

fun slot_of_bound{m,t:nat}(index: int, c: OtCoverageBoundOf(m, t)): OtSlotOf(t) = let
    val i = airlock_int(index)
in
    if i >= 0 then (
        if i < c.total then
            @{found = true, at = i}
        else
            @{found = false, at = 0}
    ) else
        @{found = false, at = 0}
end

implement ot_coverage_slot_bound{n,m}{t}(b, c, gid) = let
    val r = ot_coverage_index_bound{n,m}(b, c, gid)
in
    if r.found then
        slot_of_bound{m,t}(r.index, c)
    else
        @{found = false, at = 0}
end

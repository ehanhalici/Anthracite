#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"

(* A running total of owner edges (at most the work budget) or ~1: a feature that names a lookup
   outside the table, or a count that no longer fits its budget. A total is never negative, so
   ~1 never equals a valid one; ot_plan_count_edges passes it on and the plan builder rejects the
   table. *)
typedef EdgeTotal = [r:int | ~1 <= r; r <= OT_WORK_MAX] int(r)

(* One new owner edge of lookup: the per-lookup count and the total both stay under their
   budgets (the font's own counts are far below: a lookup has at most one edge per feature). *)
fn count_edge{c1,c2,lk,k,t:nat | 4 * lk <= c1; 4 * lk <= c2; k < lk; t <= OT_WORK_MAX}(
    lookups: int(lk),
    counts: !BufN(c1),
    seen: !BufN(c2),
    lookup: int(k),
    stamp: [s:pos | s <= 65536] int(s),
    total: int(t)
):<!wrt> EdgeTotal =
    if total >= OT_WORK_BUDGET then
        ~1
    else let
        val here = bufn_get32(counts, lookup)
    in
        if here >= SZ_MAX_VALUE then
            ~1
        else let
            val () = bufn_set32(counts, lookup, here + 1)
            val () = bufn_set32(seen, lookup, stamp)
        in
            total + 1
        end
    end

(* The lookup indices of a feature lie inside its span (4 + 2*count <= length): each is a proven
   read and a uint16. *)
fun edges
    {n,o,l,c1,c2,lk,cnt,i,r,t,fe:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        cnt <= 65535;
        4 + 2 * cnt <= l;
        i + r == cnt;
        4 * lk <= c1;
        4 * lk <= c2;
        t <= OT_WORK_MAX;
        fe <= 65535
    }
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    fs: OtSpanAt(o, l),
    cnt: int(cnt),
    lookups: int(lk),
    counts: !BufN(c1),
    seen: !BufN(c2),
    feature: int(fe),
    i: int(i),
    total: int(t)
):<1> EdgeTotal =
    if r = 0 then
        total
    else let
        val lookup = ot_u16_at(b, fs, 4 + 2 * i)
    in
        if lookup < lookups then let
            val stamp = feature + 1
            val seen_here = bufn_get32(seen, lookup)
        in
            if seen_here != stamp then let
                val next = count_edge(lookups, counts, seen, lookup, stamp, total)
            in
                if next < 0 then
                    ~1
                else
                    edges(r - 1, b, fs, cnt, lookups, counts, seen, feature, i + 1, next)
            end else
                edges(r - 1, b, fs, cnt, lookups, counts, seen, feature, i + 1, total)
        end else
            ~1
    end

fun feature_edges
    {n,m:nat}
    {c1,c2,lk,t,fe:nat | m <= n; 4 * lk <= c1; 4 * lk <= c2; t <= OT_WORK_MAX; fe <= 65535}
(
    b: !BufN(n),
    f: OtFeatureInfoOf(m),
    lookups: int(lk),
    counts: !BufN(c1),
    seen: !BufN(c2),
    feature: int(fe),
    total: int(t)
):<1> EdgeTotal = let
    val cap = bufn_capacity(b)
    val fs = f.span
in
    if fs.length < 4 then
        ~1
    else let
        val cnt = ot_u16_at(b, fs, 2)
    in
        if 4 + 2 * cnt > fs.length then
            ~1
        else
            edges(cnt, b, fs, cnt, lookups, counts, seen, feature, 0, total)
    end
end

(* Feature i < f holds from the invariant i + n = f. *)
fun features
    {nb,m:nat}
    {c1,c2,cs,lk,f,i,n,t:nat |
        m <= nb;
        4 * lk <= c1;
        4 * lk <= c2;
        i + n == f;
        f <= cs;
        f <= 65535;
        t <= OT_WORK_MAX
    }
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    fr: OtRecordHeadOf(m),
    selected: !BufN(cs),
    all: int(f),
    lookups: int(lk),
    counts: !BufN(c1),
    seen: !BufN(c2),
    i: int(i),
    total: int(t)
):<1> EdgeTotal =
    if n = 0 then
        total
    else if bufn_get(selected, i) = 0 then
        features{nb,m}(n - 1, b, fr, selected, all, lookups, counts, seen, i + 1, total)
    else let
        val next = feature_edges{nb,m}(
            b,
            ot_feature_at_in{nb,m}(b, fr, i),
            lookups,
            counts,
            seen,
            i,
            total
        )
    in
        if next < 0 then
            ~1
        else
            features{nb,m}(n - 1, b, fr, selected, all, lookups, counts, seen, i + 1, next)
    end

implement ot_plan_count_edges{nb,m}{c1,c2,l}(b, fr, selected, lookups, counts, seen) = let
    val+ OtFeatureSelection(flags, f) = selected
in
    features{nb,m}(f, b, fr, flags, f, lookups, counts, seen, 0, 0)
end

(* offsets[i] for i <= l, counts[i] for i < l: i + r = l. A count below zero or past what is left
   of the budget answers ~1. *)
fun prefixes
    {c1,c2,l,i,r,t:nat | l <= 65535; 4 * l <= c1; 4 * (l + 1) <= c2; i + r == l; t <= OT_WORK_MAX}
    .<r>.
(
    r: int(r),
    counts: !BufN(c1),
    offsets: !BufN(c2),
    all: int(l),
    i: int(i),
    total: int(t)
):<!wrt> EdgeTotal = let
    val () = bufn_set32(offsets, i, total)
in
    if r = 0 then
        total
    else let
        val here = bufn_get32(counts, i)
        val budget: int(OT_WORK_MAX) = OT_WORK_BUDGET
    in
        if here < 0 then
            ~1
        else if here > budget - total then
            ~1
        else
            prefixes(r - 1, counts, offsets, all, i + 1, total + here)
    end
end

implement ot_plan_prefix(counts, offsets, n) = prefixes(n, counts, offsets, n, 0, 0)

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_features.sats"
staload "data_font/opentype/layout/ot_layout_plan_work.sats"

(* The lookup indices of a feature lie inside its span (4 + 2*count <= length): each is a proven
   read and a uint16. A feature naming a lookup outside the table answers ~1 (a total is never
   negative); ot_plan_count_edges passes it on and the plan builder rejects the table. *)
fun edges
    {n,o,l,c1,c2,lk,cnt,i,r:nat |
        o + l <= n;
        4 + 2 * cnt <= l;
        i + r == cnt;
        4 * lk <= c1;
        4 * lk <= c2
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
    feature: int,
    i: int(i),
    total: int
): int =
    if r = 0 then
        total
    else let
        val lookup = ot_u16n(b, fs, 4 + 2 * i)
    in
        if lookup < lookups then let
            val stamp = iadd(feature, 1)
            val fresh = ine(bufn_get32(seen, lookup), stamp)
            val () =
                if fresh then
                    bufn_set32(counts, lookup, iadd(bufn_get32(counts, lookup), 1))
                else
                    ()
            val () = bufn_set32(seen, lookup, stamp)
        in
            edges(
                r - 1,
                b,
                fs,
                cnt,
                lookups,
                counts,
                seen,
                feature,
                i + 1,
                iadd(total, if fresh then 1 else 0)
            )
        end else
            ~1
    end

fun feature_edges{n,c1,c2,lk:nat | 4 * lk <= c1; 4 * lk <= c2}(
    b: !BufN(n),
    f: OtFeatureInfo,
    lookups: int(lk),
    counts: !BufN(c1),
    seen: !BufN(c2),
    feature: int,
    total: int
): int = let
    val fs = ot_span_lift(f.span)
in
    if not(ot_span_in(bufn_len(b), fs)) then
        ~1
    else if fs.length < 4 then
        ~1
    else let
        val cnt = ot_u16n(b, fs, 2)
    in
        if 4 + 2 * cnt > fs.length then
            ~1
        else
            edges(cnt, b, fs, cnt, lookups, counts, seen, feature, 0, total)
    end
end

(* Feature i < f holds from the invariant i + n = f. *)
fun features{nb,c1,c2,cs,lk,f,i,n:nat | 4 * lk <= c1; 4 * lk <= c2; i + n == f; f <= cs} .<n>. (
    n: int(n),
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !BufN(cs),
    all: int(f),
    lookups: int(lk),
    counts: !BufN(c1),
    seen: !BufN(c2),
    i: int(i),
    total: int
): int =
    if n = 0 then
        total
    else let
        val next =
            if ieq(bufn_get(selected, i), 0) then
                total
            else
                feature_edges(b, ot_feature_at_in(b, info, i), lookups, counts, seen, i, total)
    in
        if ilt(next, 0) then
            ~1
        else
            features(n - 1, b, info, selected, all, lookups, counts, seen, i + 1, next)
    end

implement ot_plan_count_edges(b, info, selected, lookups, counts, seen) = let
    val+ OtFeatureSelection(flags, f) = selected
    val total = airlock_int(features(f, b, info, flags, f, lookups, counts, seen, 0, 0))
in
    if total >= 0 then total else ~1
end

(* offsets[i] for i <= l, counts[i] for i < l: i + r = l. *)
fun prefixes{c1,c2,l,i,r:nat | 4 * l <= c1; 4 * (l + 1) <= c2; i + r == l} .<r>. (
    r: int(r),
    counts: !BufN(c1),
    offsets: !BufN(c2),
    all: int(l),
    i: int(i),
    total: int
): int = let
    val () = bufn_set32(offsets, i, total)
in
    if r = 0 then
        total
    else
        prefixes(r - 1, counts, offsets, all, i + 1, iadd(total, bufn_get32(counts, i)))
end

implement ot_plan_prefix(counts, offsets, n) = let
    val total = airlock_int(prefixes(n, counts, offsets, n, 0, 0))
in
    if total >= 0 then total else ~1
end

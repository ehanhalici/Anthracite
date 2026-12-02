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

(* The feature takes the next free owner slot of the lookup, if the capacity is not used up: the
   slot is a proven index of the owner table and the feature a uint16 by its type. *)
fun place{c1,lk,k,m,fe:nat | 4 * lk <= c1; k < lk; m <= OT_WORK_MAX; fe <= 65535}{lo:addr}(
    lookups: int(lk),
    cursors: !BufN(c1),
    owners: !arrayptr(OtPlanOwner, lo, m),
    capacity: int(m),
    lookup: int(k),
    feature: int(fe)
): bool = let
    val at = bufn_get32(cursors, lookup)
in
    if at < 0 then
        false
    else if at >= capacity then
        false
    else let
        val () = arrayptr_set_at<OtPlanOwner>(owners, at, feature)
        val () = bufn_set32(cursors, lookup, at + 1)
    in
        true
    end
end

(* The lookup indices of a feature lie inside its span (4 + 2*count <= length): each is a proven
   read and a uint16, so only the lookup count and the owner capacity bound it further. A
   violation answers false and the plan builder rejects the table. *)
fun edges
    {n,o,l,c1,c2,lk,m,cnt,i,r,fe:nat |
        o + l <= n;
        cnt <= 65535;
        4 + 2 * cnt <= l;
        i + r == cnt;
        4 * lk <= c1;
        4 * lk <= c2;
        m <= OT_WORK_MAX;
        fe <= 65535
    }
    {lo:addr}
    .<r>.
(
    r: int(r),
    b: !BufN(n),
    fs: OtSpanAt(o, l),
    cnt: int(cnt),
    lookups: int(lk),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner, lo, m),
    capacity: int(m),
    feature: int(fe),
    i: int(i)
): bool =
    if r = 0 then
        true
    else let
        val lookup = ot_u16n(b, fs, 4 + 2 * i)
    in
        if lookup < lookups then let
            val stamp = feature + 1
            val fresh = bufn_get32(seen, lookup) != stamp
            val placed =
                if fresh then
                    place(lookups, cursors, owners, capacity, lookup, feature)
                else
                    true
            val () = bufn_set32(seen, lookup, stamp)
        in
            if placed then
                edges(r - 1, b, fs, cnt, lookups, cursors, seen, owners, capacity, feature, i + 1)
            else
                false
        end else
            false
    end

fun feature_edges
    {n,c1,c2,lk,m,fe:nat | 4 * lk <= c1; 4 * lk <= c2; m <= OT_WORK_MAX; fe <= 65535}
    {lo:addr}
(
    b: !BufN(n),
    f: OtFeatureInfo,
    lookups: int(lk),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner, lo, m),
    capacity: int(m),
    feature: int(fe)
): bool = let
    val fs = ot_span_lift(f.span)
in
    if not(ot_span_in(bufn_len(b), fs)) then
        false
    else if fs.length < 4 then
        false
    else let
        val cnt = ot_u16n(b, fs, 2)
    in
        if 4 + 2 * cnt > fs.length then
            false
        else
            edges(cnt, b, fs, cnt, lookups, cursors, seen, owners, capacity, feature, 0)
    end
end

(* Feature i < f holds from the invariant i + n = f. *)
fun features
    {nb,c1,c2,cs,lk,m,f,i,n:nat |
        4 * lk <= c1;
        4 * lk <= c2;
        m <= OT_WORK_MAX;
        i + n == f;
        f <= cs;
        f <= 65535
    }
    {lo:addr}
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    info: &OtLayoutInfo,
    selected: !BufN(cs),
    all: int(f),
    lookups: int(lk),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner, lo, m),
    capacity: int(m),
    i: int(i)
): bool =
    if n = 0 then
        true
    else if bufn_get(selected, i) = 0 then
        features(n - 1, b, info, selected, all, lookups, cursors, seen, owners, capacity, i + 1)
    else if feature_edges(
        b,
        ot_feature_at_in(b, info, i),
        lookups,
        cursors,
        seen,
        owners,
        capacity,
        i
    )
    then
        features(n - 1, b, info, selected, all, lookups, cursors, seen, owners, capacity, i + 1)
    else
        false

implement ot_plan_fill(b, info, selected, lookups, cursors, seen, owners, capacity) = let
    val+ OtFeatureSelection(flags, f) = selected
in
    features(f, b, info, flags, f, lookups, cursors, seen, owners, capacity, 0)
end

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
   slot is a proven index of the owner table and the feature a row of the list by its type. *)
fn place
    {f:nat | f <= 65535}
    {c1,lk,k,m,fe:nat | 4 * lk <= c1; k < lk; m <= OT_WORK_MAX; fe < f}
    {lo:addr}
(
    lookups: int(lk),
    cursors: !BufN(c1),
    owners: !arrayptr(OtPlanOwner(f), lo, m),
    capacity: int(m),
    lookup: int(k),
    feature: int(fe)
):<!wrt> bool = let
    val at = bufn_get32(cursors, lookup)
in
    if at < 0 then
        false
    else if at >= capacity then
        false
    else let
        val () = arrayptr_set_at<OtPlanOwner(f)>(owners, at, feature)
        val () = bufn_set32(cursors, lookup, at + 1)
    in
        true
    end
end

(* The lookup indices of a feature lie inside its span (4 + 2*count <= length): each is a proven
   read and a uint16, so only the lookup count and the owner capacity bound it further. A
   violation answers false and the plan builder rejects the table. *)
fun edges
    {f:nat | f <= 65535}
    {n,o,l,c1,c2,lk,m,cnt,i,r,fe:nat |
        o + l <= n;
        o + l <= SZ_MAX;
        cnt <= 65535;
        4 + 2 * cnt <= l;
        i + r == cnt;
        4 * lk <= c1;
        4 * lk <= c2;
        m <= OT_WORK_MAX;
        fe < f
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
    owners: !arrayptr(OtPlanOwner(f), lo, m),
    capacity: int(m),
    feature: int(fe),
    i: int(i)
):<1> bool =
    if r = 0 then
        true
    else let
        val lookup = ot_u16_at(b, fs, 4 + 2 * i)
    in
        if lookup >= lookups then
            false
        else let
            val stamp = feature + 1
            val fresh = bufn_get32(seen, lookup) != stamp
            val placed =
                if fresh then
                    place{f}(lookups, cursors, owners, capacity, lookup, feature)
                else
                    true
            val () = bufn_set32(seen, lookup, stamp)
        in
            if placed then
                edges{f}(
                    r - 1,
                    b,
                    fs,
                    cnt,
                    lookups,
                    cursors,
                    seen,
                    owners,
                    capacity,
                    feature,
                    i + 1
                )
            else
                false
        end
    end

fun feature_edges
    {f:nat | f <= 65535}
    {n,m:nat}
    {c1,c2,lk,mm,fe:nat | m <= n; 4 * lk <= c1; 4 * lk <= c2; mm <= OT_WORK_MAX; fe < f}
    {lo:addr}
(
    b: !BufN(n),
    info: OtFeatureInfoOf(m),
    lookups: int(lk),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner(f), lo, mm),
    capacity: int(mm),
    feature: int(fe)
):<1> bool = let
    val cap = bufn_capacity(b)
in
    case+ info.kind of
    | FeatureOutside() => false
    | FeaturePresent() => edges{f}(
            info.count,
            b,
            info.span,
            info.count,
            lookups,
            cursors,
            seen,
            owners,
            capacity,
            feature,
            0
        )
end

(* Feature i < f holds from the invariant i + n = f. *)
fun features
    {nb,m:nat}
    {c1,c2,cs,lk,mm,f,i,n:nat |
        m <= nb;
        4 * lk <= c1;
        4 * lk <= c2;
        mm <= OT_WORK_MAX;
        i + n == f;
        f <= cs;
        f <= 65535
    }
    {lo:addr}
    .<n>.
(
    n: int(n),
    b: !BufN(nb),
    fr: OtRecordFitAt(m, f),
    selected: !BufN(cs),
    all: int(f),
    lookups: int(lk),
    cursors: !BufN(c1),
    seen: !BufN(c2),
    owners: !arrayptr(OtPlanOwner(f), lo, mm),
    capacity: int(mm),
    i: int(i)
):<1> bool =
    if n = 0 then
        true
    else if bufn_get(selected, i) = 0 then
        features{nb,m}(n - 1, b, fr, selected, all, lookups, cursors, seen, owners, capacity, i + 1)
    else if feature_edges{f}{nb,m}(
        b,
        ot_feature_at_in{nb,m}(b, fr, i),
        lookups,
        cursors,
        seen,
        owners,
        capacity,
        i
    )
    then
        features{nb,m}(n - 1, b, fr, selected, all, lookups, cursors, seen, owners, capacity, i + 1)
    else
        false

implement ot_plan_fill{nb,m,f}{c1,c2,l,mm}{lo}(
    b,
    fr,
    selected,
    lookups,
    cursors,
    seen,
    owners,
    capacity
) = let
    val+ OtFeatureSelection(flags, f) = selected
in
    features{nb,m}(f, b, fr, flags, f, lookups, cursors, seen, owners, capacity, 0)
end

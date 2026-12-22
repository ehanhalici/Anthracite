staload "mem.sats"
staload "foundation/arith.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"

fun ot_anchor_missing():<> OtAnchorSlot
(* A count the work budget holds is a natural within OT_ANCHOR_SLOTS_MAX, by the type. *)
fun ot_anchor_cache_capacity{c:int}(
    count: int(c)
):<> [r:bool | ~r || (0 <= c && c <= OT_ANCHOR_SLOTS_MAX)] bool(r)
(* A floor the caller does not bound: one inside the parent is accepted, any other is the bounds
   error. Only the conformance tests call it (they hold the floor as a plain int). *)
fun ot_anchor_slot_parse{r,f:int}(
    b: !Buf,
    parent: OtSpan,
    offset: int(r),
    floor: int(f),
    presence: OtAnchorPresence
):<1> OtAnchorSlotRead
(* The same for a floor inside the parent. *)
fun ot_anchor_slot_parse_at{n,o,l,f:nat | o + l <= n; o + l <= SZ_MAX; f <= l}{r:int}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    offset: int(r),
    floor: int(f),
    presence: OtAnchorPresence
):<1> OtAnchorSlotRead
fun ot_anchor_cache_make{n:nat | n <= SZ_MAX}(count: int(n)):<1> OtAnchorCache(n, 0)
fun ot_anchor_cache_count{n,i:nat}(cache: !OtAnchorCache(n, i)):<> [n <= SZ_MAX] int(n)
fun ot_anchor_cache_filled{n,i:nat}(cache: !OtAnchorCache(n, i)):<> int(i)
fun ot_anchor_cache_append{n,i:nat | i < n}(
    cache: OtAnchorCache(n, i),
    value: OtAnchorSlot
):<!wrt> OtAnchorCache(n, i + 1)
fun ot_anchor_cache_get{n,i:nat | i < n}(cache: !OtAnchorCache(n, n), index: int(i)):<> OtAnchorSlot
fun ot_anchor_cache_dispose{n,i:nat}(cache: OtAnchorCache(n, i)):<1> void
(* fields is a uint32 list of Offset16 field locations. The parent base and
   immutable referenced bytes stay borrowed; absent slots are typed. *)
(* The floor lies inside the parent. *)
fun ot_anchor_cache_read_at{n,o,l,f:nat | o + l <= n; o + l <= SZ_MAX; f <= l}(
    b: !BufN(n),
    parent: OtSpanAt(o, l),
    fields: &Buf >> _,
    floor: int(f),
    presence: OtAnchorPresence
):<1> OtAnchorCacheRead

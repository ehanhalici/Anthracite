staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/script/script_data_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"
staload "data_text/script/script_items_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/bidi/bidi_bracket_data.sats"

(* Take cost steps from the work budget: false (nothing taken) when fewer remain. *)
fun script_items_charge{c:nat}(remaining: &Nat >> Nat, cost: int(c)):<!wrt> bool
fun script_items_wild(set: ScriptSet):<!wrt> bool
fun script_items_initial{i,k:nat}(start: int(i)):<> ScriptItemsState(i, k)
(* The cluster starting at start ends at the first boundary mark after it; the
   flag is false when the bounds hold no mark up to the end of the text. *)
fn script_items_cluster{m,n,k,i:nat | m <= SZ_MAX; i < m}(
    data: !ScriptData,
    text: !ScalarTextOf(m),
    w: !ScriptItemsWorkspace(m, n, k),
    m: int(m),
    start: int(i)
):<1> [j:int | i < j; j <= m] @(bool, int(j), ScriptSet)
fun script_items_choice{m,n,k,c:nat | c <= k}(
    w: !ScriptItemsWorkspace(m, n, k),
    count: int(c),
    preferred: ScriptCode
):<> ScriptCode
fun script_items_candidate{m,n,k,c:nat | c <= k}(
    data: !ScriptData,
    w: !ScriptItemsWorkspace(m, n, k),
    k: int(k),
    set: ScriptSet,
    count: int(c),
    preferred: ScriptCode,
    remaining: &Nat >> Nat
):<!wrt> ScriptCandidate(k)
fun script_items_fill{m,n,k,s,f:nat | s <= f; f <= m}(
    w: !ScriptItemsWorkspace(m, n, k),
    start: int(s),
    finish: int(f),
    code: ScriptCode
):<!wrt> void
fun script_items_pair{m,n,k,i,d:nat | i < m; d <= i}(
    brackets: !BidiBracketsOf(n),
    w: !ScriptItemsWorkspace(m, n, k),
    cp: UnicodeScalar,
    index: int(i),
    depth: int(d)
):<1> ScriptPair(m, i)
fun script_items_pair_set{m,n,k,i,s:nat | s <= i; i < m}(
    w: !ScriptItemsWorkspace(m, n, k),
    set: ScriptSet,
    pair: ScriptPair(m, i),
    start: int(s),
    index: int(i)
):<> ScriptSet
fun script_items_pair_reset{m,n,k:nat}(w: !ScriptItemsWorkspace(m, n, k), total: int(n)):<!wrt> void
fun script_items_walk{m,n,k:nat | m <= SZ_MAX}(
    data: !ScriptData,
    bidi: !PropertyMap(2),
    text: !ScalarTextOf(m),
    brackets: !BidiBracketsOf(n),
    w: !ScriptItemsWorkspace(m, n, k),
    m: int(m),
    k: int(k),
    remaining: &Nat >> Nat
):<1> ScriptItemsStatus

staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/script/script_types.sats"

(* Allocation cap (bytes/words of the item workspace) and work budget (charged per cluster and
   candidate) of one itemization; exceeding either answers ScriptItemsCapacity. *)
macdef SCRIPT_ITEMS_ALLOCATION_LIMIT = 268435456

stadef SCRIPT_ITEMS_LIMIT = 268435456

macdef SCRIPT_ITEMS_WORK_BUDGET = 268435456
(* SCRIPT_ITEMS_ALLOCATION_LIMIT / 4: the most words of one column. *)
macdef SCRIPT_ITEMS_ALLOCATION_WORDS = 67108864

datatype ScriptItemsStatus =
      ScriptItemsReady
    | ScriptItemsCapacity

(* The n codes, one per scalar, in a typed column. *)
datavtype ScriptItemsOf(n:int) =
    {l:addr | 0 <= n; n <= SZ_MAX} ScriptItems(n) of (arrayptr(ScriptValue, l, n), int(n))

vtypedef ScriptItems = [n:nat] ScriptItemsOf(n)

datavtype ScriptItemsRead =
      ScriptItemsAccepted of ScriptItems
    | ScriptItemsRejected of ScriptItemsStatus

(* The stack depth of the last open bracket of a pair, ~1 when none is open. *)
typedef ScriptHead(m:int) = [d:int | ~1 <= d; d < m] int(d)

(* An open bracket of a text of m scalars: its row among the n bracket rows, its scalar index and
   the head of its row before it. *)
typedef ScriptBracket(m:int,n:int) = @{
    slot = natLt(n),
    index = natLt(m),
    previous = ScriptHead(m)
}

(* A single owner per operation; no per-scalar/cluster/punctuation allocation.
   m scalars, n bracket rows, k candidate slots: the counts are static and every column is typed,
   so output/stack/heads/candidates give back a script, a bracket slot, a scalar index or a depth
   with no check; bounds holds m+1 boundary bytes. The counts are sizes: 12 * m, 4 * n and 4 * k
   bytes are at most SZ_MAX. *)
datavtype ScriptItemsWorkspace(m:int,n:int,k:int) =
    {b:nat |
        m + 1 <= b;
        12 * m <= SZ_MAX;
        4 * n <= SZ_MAX;
        4 * k <= SZ_MAX
    }{lo,ls,lh,lc:addr} ScriptItemsWorkspace(m, n, k) of (
        arrayptr(ScriptValue, lo, m),
        BufN(b),
        arrayptr(ScriptBracket(m, n), ls, m),
        arrayptr(ScriptHead(m), lh, n),
        arrayptr(ScriptValue, lc, k)
    )

(* The run state before the scalar at position i: run start, candidate count and
   bracket depth are bounded by i, i and k (not data: types). *)
typedef ScriptItemsState(i:int,k:int) = [s,c,d:nat | s <= i; c <= k; d <= i] @{
    start = int(s),
    count = int(c),
    preferred = ScriptCode,
    depth = int(d)
}

(* The opening of a closed pair: its scalar index in a text of m, or ~1 when the scalar closes
   nothing. *)
typedef ScriptOpening(m:int) = [i:int | ~1 <= i; i < m] int(i)

(* A bracket step: the pair it closes and the depth after it, or a bracket head that names no open
   bracket (rejected, not repaired). *)
datatype ScriptPairStatus =
      ScriptPairKept
    | ScriptPairCorrupt

typedef ScriptPair(m:int,i:int) = [d:nat | d <= i + 1] @{
    opening = ScriptOpening(m),
    depth = int(d),
    status = ScriptPairStatus
}

(* A candidate step: the narrowed candidates, or the work budget spent. *)
datatype ScriptCandidateStatus =
      ScriptCandidateKept
    | ScriptCandidateOverBudget

typedef ScriptCandidate(k:int) = [c:nat | c <= k] @{
    count = int(c),
    preferred = ScriptCode,
    status = ScriptCandidateStatus
}

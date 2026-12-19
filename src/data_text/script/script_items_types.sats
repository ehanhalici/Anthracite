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

(* n codes, one word each, in a buffer of c bytes: every index below n is a stored word. *)
datavtype ScriptItems =
    {c,n:nat | 4 * n <= c} ScriptItems of (BufN(c), int(n))

datavtype ScriptItemsRead =
      ScriptItemsAccepted of ScriptItems
    | ScriptItemsRejected of ScriptItemsStatus

(* A single owner per operation; no per-scalar/cluster/punctuation allocation.
   m scalars, n bracket rows, k candidate slots: the capacities are static, so
   output/bounds/stack/heads/candidates are read and written at proven offsets.
   output: m words; bounds: m+1 bytes; stack: 3 words per open bracket (at most m);
   heads: one word per bracket row; candidates: k words. The word columns are sizes (at most
   SZ_MAX bytes), so every offset and count below them is a size too. *)
datavtype ScriptItemsWorkspace(m:int,n:int,k:int) =
    {o,b,s,h,c:nat |
        o <= SZ_MAX;
        s <= SZ_MAX;
        h <= SZ_MAX;
        c <= SZ_MAX;
        4 * m <= o;
        m + 1 <= b;
        12 * m <= s;
        4 * n <= h;
        4 * k <= c
    } ScriptItemsWorkspace(m, n, k) of (BufN(o), BufN(b), BufN(s), BufN(h), BufN(c))

(* The run state before the scalar at position i: run start, candidate count and
   bracket depth are bounded by i, i and k (not data: types). *)
typedef ScriptItemsState(i:int,k:int) = [s,c,d:nat | s <= i; c <= k; d <= i] @{
    start = int(s),
    count = int(c),
    preferred = ScriptCode,
    depth = int(d)
}

(* The opening of a closed pair: its scalar index as the stack stored it (a stored word, read
   back with no range but its 32 bits), or ~1 when the scalar closes nothing. *)
typedef ScriptOpening = I32

(* A bracket step: the pair it closes and the depth after it, or a stored stack/head word out of
   range (rejected, not repaired). *)
datatype ScriptPairStatus =
      ScriptPairKept
    | ScriptPairCorrupt

typedef ScriptPair(i:int) = [d:nat | d <= i + 1] @{
    opening = ScriptOpening,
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

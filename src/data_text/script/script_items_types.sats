staload "mem.sats"
staload "data_text/script/script_types.sats"

(* Allocation cap (bytes/words of the item workspace) and work budget (charged per cluster and
   candidate) of one itemization; exceeding either answers ScriptItemsCapacity. *)
macdef SCRIPT_ITEMS_ALLOCATION_LIMIT = 268435456
macdef SCRIPT_ITEMS_WORK_BUDGET = 268435456

datatype ScriptItemsStatus =
      ScriptItemsReady
    | ScriptItemsCapacity

datavtype ScriptItems =
    ScriptItems of (Buf, [n:nat] int(n))

datavtype ScriptItemsRead =
      ScriptItemsAccepted of ScriptItems
    | ScriptItemsRejected of ScriptItemsStatus

(* A single owner per operation; no per-scalar/cluster/punctuation allocation.
   m scalars, n bracket rows, k candidate slots: the capacities are static, so
   output/bounds/stack/heads/candidates are read and written at proven offsets.
   output: m words; bounds: m+1 bytes; stack: 3 words per open bracket (at most m);
   heads: one word per bracket row; candidates: k words. *)
datavtype ScriptItemsWorkspace(m:int,n:int,k:int) =
    {o,b,s,h,c:nat |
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

(* valid is false when a stored stack/head word is out of range (rejected, not repaired). *)
typedef ScriptPair(i:int) = [d:nat | d <= i + 1] @{
    opening = int,
    depth = int(d),
    valid = bool
}

typedef ScriptCandidate(k:int) = [c:nat | c <= k] @{
    count = int(c),
    preferred = ScriptCode,
    valid = bool
}

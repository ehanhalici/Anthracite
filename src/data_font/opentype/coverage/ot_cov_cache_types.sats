staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"

(* Native flat descriptors, not serialized semantic tags. The coverages are bound to the first m bytes of
   the image once, when they are appended; the filled prefix is a type index, so a partially initialized
   cache cannot be queried. *)
datavtype OtCoverageCache(int,int,int) =
    | {m,n:nat}{i:nat | i <= n}{l:addr} OtCoverageCache(m, n, i) of (
          arrayptr(OtCoverageBound(m), l, n),
          int(n),
          int(i)
      )

datavtype OtCoverageCacheReadOf(m:int) =
    | {n:nat} CoverageCacheBoundAccepted(m) of OtCoverageCache(m, n, n)
    | CoverageCacheBoundRejected(m) of OtError

(* The result for a holder that reads with a plain !Buf: the image length stays existential. *)
datavtype OtCoverageCacheRead =
    | {m,n:nat} CoverageCacheAccepted of OtCoverageCache(m, n, n)
    | CoverageCacheRejected of OtError

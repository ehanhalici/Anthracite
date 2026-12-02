staload "mem.sats"
staload "foundation/arith.sats"

(* Table builder graph over r rows and e mapping words. Each node array holds
   r+1 words and each edge array e+1, fixed when the graph is made (4r and 4e stay within
   SZ_MAX); the meta buffer is four words (next edge, queue head, queue tail, rejected
   flag): a handle outside the fixed counts is not followed, it sets the flag and reads as ~1, and
   norm_graph_valid reports it, so the builder rejects the table. *)
datavtype NormalizationGraph =
    {r,e:nat | 4 * r <= SZ_MAX; 4 * e <= SZ_MAX} NormalizationGraph of (
        BufN(4 * r + 4),
        BufN(4 * r + 4),
        BufN(4 * e + 4),
        BufN(4 * e + 4),
        BufN(4 * r + 4),
        BufN(16),
        int(r),
        int(e)
    )

fun norm_graph_make{r,e:nat | 4 * r <= SZ_MAX; 4 * e <= SZ_MAX}(
    rows: int(r),
    mappings: int(e)
): NormalizationGraph
fun norm_graph_dispose(graph: NormalizationGraph): void
(* Each read is a handle or count, or ~1 for none / a handle outside the graph (which also sets the rejected flag). *)
fun norm_graph_head{k:int}(graph: !NormalizationGraph, node: int(k)): [h:int | h >= ~1] int(h)
fun norm_graph_pending{k:int}(graph: !NormalizationGraph, node: int(k)): [p:int | p >= ~1] int(p)
fun norm_graph_target{k:int}(graph: !NormalizationGraph, edge: int(k)): [h:int | h >= ~1] int(h)
fun norm_graph_next{k:int}(graph: !NormalizationGraph, edge: int(k)): [h:int | h >= ~1] int(h)
fun norm_graph_add{c,p:int}(graph: !NormalizationGraph, child: int(c), parent: int(p)): void
fun norm_graph_push{k:int}(graph: !NormalizationGraph, node: int(k)): void
(* The next queued node, or ~1 when the queue is empty. *)
fun norm_graph_pop(graph: !NormalizationGraph): [h:int | h >= ~1] int(h)
fun norm_graph_valid(graph: !NormalizationGraph): bool
(* Nodes popped so far (~1 when the stored count is not a count: the graph is then rejected). *)
fun norm_graph_processed(graph: !NormalizationGraph): [n:int | n >= ~1] int(n)
fun norm_graph_complete_dependency{k:int}(graph: !NormalizationGraph, node: int(k)): bool

staload "mem.sats"

(* Table builder graph over r rows and e mapping words. Each node array holds
   r+1 words and each edge array e+1, fixed when the graph is made; the meta
   buffer is four words (next edge, queue head, queue tail, rejected flag): a handle
   outside the fixed counts is not followed, it sets the flag and reads as ~1, and
   norm_graph_valid reports it, so the builder rejects the table. *)
datavtype NormalizationGraph =
    {r,e:nat} NormalizationGraph of (
        BufN(4 * r + 4),
        BufN(4 * r + 4),
        BufN(4 * e + 4),
        BufN(4 * e + 4),
        BufN(4 * r + 4),
        BufN(16),
        int(r),
        int(e)
    )

fun norm_graph_make{r,e:nat}(rows: int(r), mappings: int(e)): NormalizationGraph
fun norm_graph_dispose(graph: NormalizationGraph): void
(* Each read is a handle or count, or ~1 for none / a handle outside the graph (which also sets the rejected flag). *)
fun norm_graph_head(graph: !NormalizationGraph, node: int): [h:int | h >= ~1] int(h)
fun norm_graph_pending(graph: !NormalizationGraph, node: int): [p:int | p >= ~1] int(p)
fun norm_graph_target(graph: !NormalizationGraph, edge: int): [h:int | h >= ~1] int(h)
fun norm_graph_next(graph: !NormalizationGraph, edge: int): [h:int | h >= ~1] int(h)
fun norm_graph_add(graph: !NormalizationGraph, child: int, parent: int): void
fun norm_graph_push(graph: !NormalizationGraph, node: int): void
(* The next queued node, or ~1 when the queue is empty. *)
fun norm_graph_pop(graph: !NormalizationGraph): [h:int | h >= ~1] int(h)
fun norm_graph_valid(graph: !NormalizationGraph): bool
(* Nodes popped so far. *)
fun norm_graph_processed(graph: !NormalizationGraph): [n:nat] int(n)
fun norm_graph_complete_dependency(graph: !NormalizationGraph, node: int): bool

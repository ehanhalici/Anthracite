staload "mem.sats"
(* Table builder graph over r rows and e mapping words. Each node array holds
   r+1 words and each edge array e+1, fixed when the graph is made; the meta
   buffer is four words (next edge, queue head, queue tail, rejected flag): a handle
   outside the fixed counts is not followed, it sets the flag and reads as ~1, and
   norm_graph_valid reports it, so the builder rejects the table. *)
datavtype NormalizationGraph = {r,e:nat}
  NormalizationGraph of (BufN(4*r+4), BufN(4*r+4), BufN(4*e+4), BufN(4*e+4), BufN(4*r+4), BufN(16), int(r), int(e))
fun norm_graph_make{r,e:nat}(rows: int(r), mappings: int(e)): NormalizationGraph
fun norm_graph_dispose(graph: NormalizationGraph): void
fun norm_graph_head(graph: !NormalizationGraph, node: int): int
fun norm_graph_pending(graph: !NormalizationGraph, node: int): int
fun norm_graph_target(graph: !NormalizationGraph, edge: int): int
fun norm_graph_next(graph: !NormalizationGraph, edge: int): int
fun norm_graph_add(graph: !NormalizationGraph, child: int, parent: int): void
fun norm_graph_push(graph: !NormalizationGraph, node: int): void
fun norm_graph_pop(graph: !NormalizationGraph): int
fun norm_graph_valid(graph: !NormalizationGraph): bool
fun norm_graph_processed(graph: !NormalizationGraph): int
fun norm_graph_complete_dependency(graph: !NormalizationGraph, node: int): bool

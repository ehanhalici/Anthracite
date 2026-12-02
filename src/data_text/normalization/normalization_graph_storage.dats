#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_graph.sats"
#include "data_text/normalization/normalization_word.hats"

(* A stored word of a graph array of k + 1 words (4k + 4 <= SZ_MAX bytes), read with its 32-bit
   range in the type. *)
fn graph_word{k,i:nat | i <= k; 4 * k <= SZ_MAX}(b: !BufN(4 * k + 4), k: int(k), i: int(i)): I32 =
    norm_raw_word(b, i)

(* A stored handle or count is ~1 or more; any other word is not one (~1). *)
fn handle_of{w:int}(w: int(w)):<> [h:int | h >= ~1] int(h) = if w >= ~1 then w else ~1

(* A handle outside the counts fixed at make time is never followed: it sets the
   rejected flag (meta word 3), reads as ~1, and norm_graph_valid reports it. *)
fn reject(meta: !BufN(16)): void = bufn_set32(meta, 3, 1)

fn graph_invalid(meta: !BufN(16)): [h:int | h >= ~1] int(h) = let
    val () = reject(meta)
in
    ~1
end

fun init_heads{r,i:nat | i <= r; 4 * r <= SZ_MAX} .<r-i>. (
    heads: !BufN(4 * r + 4),
    r: int(r),
    i: int(i)
): void =
    if i >= r then
        ()
    else let
        val () = bufn_set32(heads, i, ~1)
    in
        init_heads(heads, r, i + 1)
    end

implement norm_graph_make{r0,e0}(r, e) = let
    val heads = bufn_make(4 * r + 4)
    val () = init_heads(heads, r, 0)
in
    NormalizationGraph(
        heads,
        bufn_make(4 * r + 4),
        bufn_make(4 * e + 4),
        bufn_make(4 * e + 4),
        bufn_make(4 * r + 4),
        bufn_make(16),
        r,
        e
    )
end

(* A node or edge handle is supplied by the builder or read from the graph's own words: each
   public operation compares it once with the fixed r / e, then the buffer accesses are proven. *)
fn node_read{r,k:int | 4 * r <= SZ_MAX; 0 <= r}(
    words: !BufN(4 * r + 4),
    meta: !BufN(16),
    r: int(r),
    k: int(k)
): [h:int | h >= ~1] int(h) =
    if k < 0 then
        graph_invalid(meta)
    else if k < r then
        handle_of(graph_word(words, r, k))
    else
        graph_invalid(meta)

implement norm_graph_head(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    node_read(heads, meta, r, node)
end

implement norm_graph_pending(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    node_read(pending, meta, r, node)
end

implement norm_graph_target(graph, edge) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    node_read(targets, meta, e, edge)
end

implement norm_graph_next(graph, edge) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    node_read(next, meta, e, edge)
end

(* The parent's pending count grows by one; a count at the largest int is no count (rejected). *)
fn link{r,e,c,p,k:nat | c < r; p < r; k < e; 4 * r <= SZ_MAX; 4 * e <= SZ_MAX}(
    r: int(r),
    e: int(e),
    heads: !BufN(4 * r + 4),
    pending: !BufN(4 * r + 4),
    targets: !BufN(4 * e + 4),
    next: !BufN(4 * e + 4),
    meta: !BufN(16),
    child: int(c),
    parent: int(p),
    edge: int(k)
): void = let
    val () = bufn_set32(targets, edge, parent)
    val () = bufn_set32(next, edge, graph_word(heads, r, child))
    val () = bufn_set32(heads, child, edge)
    val count = graph_word(pending, r, parent)
    val () = bufn_set32(meta, 0, edge + 1)
in
    if count < 0 then
        reject(meta)
    else if count >= SZ_MAX_VALUE then
        reject(meta)
    else
        bufn_set32(pending, parent, count + 1)
end

implement norm_graph_add(graph, child, parent) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val k = handle_of(norm_raw_word(meta, 0))
in
    if child < 0 then
        reject(meta)
    else if child >= r then
        reject(meta)
    else if parent < 0 then
        reject(meta)
    else if parent >= r then
        reject(meta)
    else if k < 0 then
        reject(meta)
    else if k >= e then
        reject(meta)
    else
        link(r, e, heads, pending, targets, next, meta, child, parent, k)
end

implement norm_graph_push(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val tail = norm_raw_word(meta, 2)
in
    if tail < 0 then
        reject(meta)
    else if tail >= r then
        reject(meta)
    else let
        val () = bufn_set32(queue, tail, node)
    in
        bufn_set32(meta, 2, tail + 1)
    end
end

implement norm_graph_pop(graph) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val head = norm_raw_word(meta, 1)
    val tail = norm_raw_word(meta, 2)
in
    if head >= tail then
        ~1
    else if head < 0 then
        graph_invalid(meta)
    else if head >= r then
        graph_invalid(meta)
    else let
        val node = handle_of(graph_word(queue, r, head))
        val () = bufn_set32(meta, 1, head + 1)
    in
        node
    end
end

implement norm_graph_valid(graph) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    norm_raw_word(meta, 3) = 0
end

implement norm_graph_processed(graph) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val popped = norm_raw_word(meta, 1)
in
    if popped >= 0 then popped else ~1
end

implement norm_graph_complete_dependency(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    if node < 0 then let
        val () = reject(meta)
    in
        false
    end else if node >= r then let
        val () = reject(meta)
    in
        false
    end else let
        val old = graph_word(pending, r, node)
    in
        if old > ~2147483648 then let
            val () = bufn_set32(pending, node, old - 1)
        in
            old = 1
        end else let
            val () = reject(meta)
        in
            false
        end
    end
end

implement norm_graph_dispose(graph) = let
    val+ ~NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val () = bufn_free(heads)
    val () = bufn_free(pending)
    val () = bufn_free(targets)
    val () = bufn_free(next)
    val () = bufn_free(queue)
in
    bufn_free(meta)
end

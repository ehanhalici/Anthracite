#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/checked_ix.hats"
staload "data_text/normalization/normalization_graph.sats"

(* A handle outside the counts fixed at make time is never followed: it sets the
   rejected flag (meta word 3), reads as ~1, and norm_graph_valid reports it. *)
fun reject(meta: !BufN(16)): void = bufn_set32(meta, 3, 1)

fun graph_invalid(meta: !BufN(16)): [h:int | h >= ~1] int(h) = let
    val () = reject(meta)
in
    ~1
end

fun graph_invalid_void(meta: !BufN(16)): void = reject(meta)

fun init_heads{r,i:nat | i <= r} .<r-i>. (heads: !BufN(4 * r + 4), r: int(r), i: int(i)): void =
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

(* A node or edge handle is an int read from the graph's own words or supplied
   by the builder: each public operation checks its handles once against the
   fixed r / e, then the buffer accesses are proven. *)
implement norm_graph_head(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val k = airlock_int(node)
in
    if k >= 0 then (
        if k < r then
            checked_or_neg1("norm_graph_head", bufn_get32(heads, k))
        else
            graph_invalid(meta)
    ) else
        graph_invalid(meta)
end

implement norm_graph_pending(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val k = airlock_int(node)
in
    if k >= 0 then (
        if k < r then
            checked_or_neg1("norm_graph_pending", bufn_get32(pending, k))
        else
            graph_invalid(meta)
    ) else
        graph_invalid(meta)
end

implement norm_graph_target(graph, edge) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val k = airlock_int(edge)
in
    if k >= 0 then (
        if k < e then
            checked_or_neg1("norm_graph_target", bufn_get32(targets, k))
        else
            graph_invalid(meta)
    ) else
        graph_invalid(meta)
end

implement norm_graph_next(graph, edge) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
    val k = airlock_int(edge)
in
    if k >= 0 then (
        if k < e then
            checked_or_neg1("norm_graph_next", bufn_get32(next, k))
        else
            graph_invalid(meta)
    ) else
        graph_invalid(meta)
end

fun link{r,e,c,p,k:nat | c < r; p < r; k < e}(
    heads: !BufN(4 * r + 4),
    pending: !BufN(4 * r + 4),
    targets: !BufN(4 * e + 4),
    next: !BufN(4 * e + 4),
    meta: !BufN(16),
    r: int(r),
    e: int(e),
    child: int(c),
    parent: int(p),
    edge: int(k)
): void = let
    val () = bufn_set32(targets, edge, parent)
    val () = bufn_set32(next, edge, bufn_get32(heads, child))
    val () = bufn_set32(heads, child, edge)
    val () = bufn_set32(pending, parent, iadd(bufn_get32(pending, parent), 1))
in
    bufn_set32(meta, 0, iadd(edge, 1))
end

fun add_checked{r,e:nat}(
    heads: !BufN(4 * r + 4),
    pending: !BufN(4 * r + 4),
    targets: !BufN(4 * e + 4),
    next: !BufN(4 * e + 4),
    meta: !BufN(16),
    r: int(r),
    e: int(e),
    child: int,
    parent: int
): void = let
    val c = airlock_int(child)
    val p = airlock_int(parent)
    val k = airlock_int(bufn_get32(meta, 0))
in
    if c >= 0 then (
        if c < r then (
            if p >= 0 then (
                if p < r then (
                    if k >= 0 then (
                        if k < e then
                            link(heads, pending, targets, next, meta, r, e, c, p, k)
                        else
                            graph_invalid_void(meta)
                    ) else
                        graph_invalid_void(meta)
                ) else
                    graph_invalid_void(meta)
            ) else
                graph_invalid_void(meta)
        ) else
            graph_invalid_void(meta)
    ) else
        graph_invalid_void(meta)
end

implement norm_graph_add(graph, child, parent) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    add_checked(heads, pending, targets, next, meta, r, e, child, parent)
end

fun push_checked{r:nat}(queue: !BufN(4 * r + 4), meta: !BufN(16), r: int(r), node: int): void = let
    val tail = airlock_int(bufn_get32(meta, 2))
in
    if tail >= 0 then (
        if tail < r then let
            val () = bufn_set32(queue, tail, node)
        in
            bufn_set32(meta, 2, tail + 1)
        end else
            graph_invalid_void(meta)
    ) else
        graph_invalid_void(meta)
end

implement norm_graph_push(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    push_checked(queue, meta, r, node)
end

fun pop_checked{r:nat}(
    queue: !BufN(4 * r + 4),
    meta: !BufN(16),
    r: int(r)
): [h:int | h >= ~1] int(h) = let
    val head = airlock_int(bufn_get32(meta, 1))
    val tail = bufn_get32(meta, 2)
in
    if ige(head, tail) then
        ~1
    else if head >= 0 then (
        if head < r then let
            val node = checked_or_neg1("norm_graph_pop", bufn_get32(queue, head))
        in
            let
                val () = bufn_set32(meta, 1, head + 1)
            in
                node
            end
        end else
            graph_invalid(meta)
    ) else
        graph_invalid(meta)
end

implement norm_graph_pop(graph) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    pop_checked(queue, meta, r)
end

implement norm_graph_valid(graph) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    ieq(bufn_get32(meta, 3), 0)
end

implement norm_graph_processed(graph) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    checked_nat("norm_graph_processed", bufn_get32(meta, 1))
end

fun complete_checked{r:nat}(
    pending: !BufN(4 * r + 4),
    meta: !BufN(16),
    r: int(r),
    node: int
): bool = let
    val k = airlock_int(node)
in
    if k >= 0 then (
        if k < r then let
            val old = bufn_get32(pending, k)
            val () = bufn_set32(pending, k, isub(old, 1))
        in
            ieq(old, 1)
        end else let
            val () = reject(meta)
        in
            false
        end
    ) else let
        val () = reject(meta)
    in
        false
    end
end

implement norm_graph_complete_dependency(graph, node) = let
    val+ NormalizationGraph(heads, pending, targets, next, queue, meta, r, e) = graph
in
    complete_checked(pending, meta, r, node)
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

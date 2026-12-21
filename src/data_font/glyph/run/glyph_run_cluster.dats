#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"

(* [first,last] must be a forward path of the run list of at most meta.live nodes (glyph_run_selection checks it);
   a path that is not is reported as false before anything is written. *)
fun minimum{n,k:nat} .<k>. (
    left: int(k),
    s: !GlyphStorage(n),
    node: GlyphLink(n),
    last: GlyphNode(n),
    value: Nat
):<1> @(bool, Nat) =
    if left = 0 then
        @(false, value)
    else if node < 0 then
        @(false, value)
    else let
        val core = glyph_storage_core(s, node)
        and links = glyph_storage_links(s, node)
        val next: Nat =
            if value < core.cluster then
                value
            else
                core.cluster
    in
        if ieq(node, last) then
            @(true, next)
        else
            minimum(left - 1, s, links.next, last, next)
    end

fun assign{n,k:nat} .<k>. (
    left: int(k),
    s: !GlyphStorage(n),
    node: GlyphLink(n),
    last: GlyphNode(n),
    value: Nat
):<1> bool =
    if left = 0 then
        false
    else if node < 0 then
        false
    else let
        var core: GlyphCore = glyph_storage_core(s, node)
        val links = glyph_storage_links(s, node)
        val () = glyph_storage_set_core(s, node, glyph_run_new_cluster(core, value))
    in
        if ieq(node, last) then
            true
        else
            assign(left - 1, s, links.next, last, value)
    end

fn merge{n:nat}(
    s: !GlyphStorage(n),
    meta: GlyphRunMeta,
    first: GlyphNode(n),
    last: GlyphNode(n)
):<1> bool = let
    val core = glyph_storage_core(s, first)
    val live = meta.live
in
    let
        val found = minimum(live, s, first, last, core.cluster)
    in
        if found.0 then
            assign(live, s, first, last, found.1)
        else
            false
    end
end

implement glyph_run_cluster_merge(s, meta, nodes, count) = let
    val first = bufn_get32(nodes, 0)
    and last = bufn_get32(nodes, count - 1)
in
    case+ glyph_storage_node(s, first) of
    | @{found = false, at = _} => false
    | @{found = true, at = at} =>
        case+ glyph_storage_node(s, last) of
        | @{found = false, at = _} => false
        | @{found = true, at = tail} => merge(s, meta, at, tail)
end

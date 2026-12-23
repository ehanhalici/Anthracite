staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/glyph/pass/glyph_pass_work.sats"
#include "font/opentype/substitution/gsub_single_holder.hats"

typedef GlyphPassWalk = @{
    status = GlyphPassStatus,
    matches = Nat
}

(* Test holder of the primitive single-substitution pass over a holder of a bound subtable. A primitive pass,
   not an outer lookup scheduler. The caller supplies its eligibility mask after lookup filtering. Font bytes
   stay immutable and must be the same parent used to parse the table. Match count includes identities. A
   mismatched glyph domain returns the run untouched before any mutation. *)
(* A list that does not end at -1 within meta.live hops, or a node outside the run, is rejected as GlyphPassReference. *)
fun single_broken(): GlyphPassWalk = @{status = GlyphPassReference(), matches = 0}

fun single_replace{nb:nat}{n:nat}(
    b: !BufN(nb),
    t: !GsubSingle,
    s: !GlyphStorage(n),
    node: GlyphNode(n),
    core: &GlyphCore
): GlyphBit = let
    val result = gsub_single_query_n(b, t, core.glyph)
in
    if not(result.matched) then
        0
    else let
        val () = glyph_storage_set_core(s, node, glyph_run_new_glyph(core, result.glyph))
    in
        1
    end
end

fun single_visit{nb:nat}{n:nat}(
    b: !BufN(nb),
    t: !GsubSingle,
    s: !GlyphStorage(n),
    selection: GlyphSelection,
    node: GlyphNode(n),
    core: &GlyphCore
): GlyphBit =
    if glyph_pass_selected(selection, core.mask) then
        single_replace(b, t, s, node, core)
    else
        0

(* Every node visited takes at most one from the unmatched count, which starts at live and is never
   below the hops left; the match count is live - unmatched, so no counter is ever incremented. *)
fun single_walk{nb:nat}{n,live,k,u:nat | k <= u; u <= live} .<k>. (
    live: int(live),
    left: int(k),
    b: !BufN(nb),
    t: !GsubSingle,
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection,
    node: GlyphLink(n),
    unmatched: int(u)
): GlyphPassWalk =
    if left = 0 then (
        if node < 0 then
            @{status = GlyphPassApplied(), matches = live - unmatched}
        else
            single_broken()
    ) else
        case+ glyph_run_live(s, meta, node) of
        | @{found = false, at = _} => single_broken()
        | @{found = true, at = at} => let
                var core: GlyphCore = glyph_storage_core(s, at)
                val links = glyph_storage_links(s, at)
                val matched = single_visit(b, t, s, selection, at, core)
            in
                single_walk(
                    live,
                    left - 1,
                    b,
                    t,
                    s,
                    meta,
                    selection,
                    links.next,
                    unmatched - matched
                )
            end

fun glyph_pass_single_walk{nb:nat}{n:nat}(
    b: !BufN(nb),
    t: !GsubSingle,
    s: !GlyphStorage(n),
    meta: &GlyphRunMeta,
    selection: GlyphSelection
): GlyphPassWalk = let
    val live = meta.live
in
    case+ glyph_storage_link(s, meta.head) of
    | @{at = false, done = true, node = _} =>
        single_walk(live, live, b, t, s, meta, selection, ~1, live)
    | @{at = true, done = _, node = first} =>
        single_walk(live, live, b, t, s, meta, selection, first, live)
    | @{at = false, done = false, node = _} => single_broken()
end

(* Live node count the walk reports: meta.live when applied, else 0. *)
fun single_live(w: GlyphPassWalk, meta: &GlyphRunMeta): Nat =
    case+ w.status of
    | GlyphPassApplied() => meta.live
    | GlyphPassDomain() => 0
    | GlyphPassReference() => 0
    | GlyphPassCapacity() => 0
    | GlyphPassContextSet() => 0
    | GlyphPassContextRule() => 0
    | GlyphPassContextAction() => 0
    | GlyphPassSequence() => 0
    | GlyphPassLigatureTable() => 0
    | GlyphPassLigatureOffset() => 0
    | GlyphPassLigatureRule() => 0

fun glyph_pass_single{nb:nat}(
    b: !BufN(nb),
    t: !GsubSingle,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val+ GsubSingle(m, info) = t
    val+ @GlyphRun(phase, meta, s) = run
in
    if info.glyphs != meta.glyphs then let
        prval () = fold@(run)
    in
        GlyphPassResult(run, GlyphPassDomain(), 0, 0)
    end else let
        val walked = glyph_pass_single_walk(b, t, s, meta, selection)
    in
        let
            val live = single_live(walked, meta)
            prval () = fold@(run)
        in
            GlyphPassResult(run, walked.status, live, walked.matches)
        end
    end
end

#include "data_font/glyph/substitution/glyph_substitution_lookup_internal.hats"

fun outputs{nb:nat}{n,c,i,k:nat | 4 * (i + n) <= c; i + n <= k} .<n>. (
    left: int(n),
    b: !BufN(nb),
    view: GsubSequenceViewOf(k),
    output: !BufN(c),
    index: int(i)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = bufn_set32(output, index, gsub_sequence_glyph_n(b, view, index))
    in
        outputs(left - 1, b, view, output, index + 1)
    end

fn reserve(run: &GlyphRun(1) >> GlyphRun(1), capacity: Nat):<1> GlyphPassStatus = let
    val+ ~GlyphRunEdited(result, status) = glyph_run_reserve(run, capacity)
    val () = run := result
in
    glyph_substitution_edit_status(status)
end

fn expand{c,k:pos | 4 * k <= c; k <= GLYPH_RUN_OUTPUT_MAX}(
    run: &GlyphRun(1) >> GlyphRun(1),
    node: GlyphLinkId,
    output: !BufN(c),
    count: int(k),
    next: GlyphLinkId,
    used: Sz
):<1> GlyphSubstitutionStep = let
    val+ ~GlyphRunEdited(result, status) = glyph_run_multiple(run, node, output, count)
    val () = run := result
in
    glyph_substitution_done(
        glyph_substitution_edit_status(status),
        next,
        true,
        @{node = node, first = used, added = count - 1}
    )
end

(* The output table holds the k words of the sequence: 4*k <= c, ensured by reserved; the glyph IDs are written proven. *)
fn staged{nb:nat}{c,k:pos | 4 * k <= c}(
    b: !BufN(nb),
    run: &GlyphRun(1) >> GlyphRun(1),
    node: GlyphLinkId,
    view: GsubSequenceViewOf(k),
    output: !BufN(c),
    next: GlyphLinkId,
    used: Sz,
    added: SzLte(65535)
):<1> GlyphSubstitutionStep = let
    val () = outputs(view.count, b, view, output, 0)
    val status = reserve(run, used + added)
in
    case+ status of
    | GlyphPassApplied() => expand(run, node, output, view.count, next, used)
    | GlyphPassDomain() => glyph_substitution_fault(status)
    | GlyphPassReference() => glyph_substitution_fault(status)
    | GlyphPassCapacity() => glyph_substitution_fault(status)
end

(* The output buffer is grown once to the 4*k bytes of the sequence, so staged reads and writes it as an indexed table. *)
fn reserved{nb:nat}{k:pos}(
    b: !BufN(nb),
    run: &GlyphRun(1) >> GlyphRun(1),
    node: GlyphLinkId,
    view: GsubSequenceViewOf(k),
    output: &Buf >> Buf,
    next: GlyphLinkId,
    used: Sz,
    added: SzLte(65535)
):<1> GlyphSubstitutionStep = let
    val () = buf_index_var(output)
    val () = bufn_reserve(output, 4 * view.count)
    val result = staged(b, run, node, view, output, next, used, added)
    val () = buf_unindex_var(output)
in
    result
end

fn execute{nb:nat}(
    b: !BufN(nb),
    run: &GlyphRun(1) >> GlyphRun(1),
    node: GlyphLinkId,
    view: GsubSequenceView,
    output: &Buf >> Buf,
    maximum: Nat,
    remaining: &WorkLeft >> WorkLeft
):<1> GlyphSubstitutionStep = let
    val current = glyph_run_query(run, node)
    and meta = glyph_run_meta(run)
    val v = view
in
    if v.count < 1 then
        glyph_substitution_fault(GlyphPassReference())
    else let
        val added = v.count - 1
        val steps = remaining
        val used = meta.used
    in
        if v.count > steps then
            glyph_substitution_fault(GlyphPassCapacity())
        else if maximum < used + added then
            glyph_substitution_fault(GlyphPassCapacity())
        else if not(glyph_storage_capacity(used + added)) then
            glyph_substitution_fault(GlyphPassCapacity())
        else let
            val () = remaining := steps - v.count
        in
            reserved(b, run, node, v, output, current.links.next, used, added)
        end
    end
end

implement glyph_substitution_multiple(b, e, run, node, output, maximum, remaining) =
    case+ e of
    | SubstitutionGraphMultiple(h, t) => let
            val current = glyph_run_query(run, node)
            val view = ot_multiple_lookup_query_bound(b, t, current.core.glyph)
        in
            if view.matched then
                execute(b, run, node, view, output, maximum, remaining)
            else
                glyph_substitution_unchanged(current.links.next)
        end
    | SubstitutionGraphVacant() => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphSingle(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphAlternate(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphLigature(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphReverse(h, t) => glyph_substitution_fault(GlyphPassReference())
    | SubstitutionGraphContext(h, t) => glyph_substitution_fault(GlyphPassReference())

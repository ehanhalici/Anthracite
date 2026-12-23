#include "font/glyph/core/glyph_reverse_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"

fun glyph_pass_reverse_t_bound{nb:nat}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_reverse(b, t, inner_, run, selection)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_reverse(b, t, h_, run, selection)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_reverse_t(
    b: !Buf,
    t: !OtReverseLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_reverse_t_bound(b, t, m, run, selection)
    val () = buf_unindex_borrow(b)
in
    r
end

fun glyph_pass_reverse_budget_t_bound{nb:nat}(
    b: !BufN(nb),
    t: !OtReverseLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection,
    remaining: &WorkLeft >> WorkLeft
): GlyphPassResult(1) = let
    val len_ = bufn_capacity(b)
    val+ GlyphMetadataBox(inner_) = m
in
    if glyph_metadata_image(inner_) = len_ then
        glyph_pass_reverse_budget(b, t, inner_, run, selection, remaining)
    else let
        val h_ = glyph_metadata_retarget(len_, inner_)
        val r_ = glyph_pass_reverse_budget(b, t, h_, run, selection, remaining)
        val () = glyph_metadata_dispose_of(h_)
    in
        r_
    end
end

fun glyph_pass_reverse_budget_t(
    b: !Buf,
    t: !OtReverseLookup,
    m: !GlyphMetadata,
    run: GlyphRun(1),
    selection: GlyphSelection,
    remaining: &WorkLeft >> WorkLeft
): GlyphPassResult(1) = let
    val () = buf_index_borrow(b)
    val r = glyph_pass_reverse_budget_t_bound(b, t, m, run, selection, remaining)
    val () = buf_unindex_borrow(b)
in
    r
end

fun budget(b: !Buf, t: !OtReverseLookup, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    and remaining: WorkLeft = 5
    val+ ~GlyphPassResult(r, status, visited, matches) = glyph_pass_reverse_budget_t(
        b,
        t,
        m,
        reverse_pass_run(4, errors),
        @{kind = GlyphAll(), mask = 0u},
        remaining
    )
    val a = glyph_run_query(r, 0)
    and c = glyph_run_query(r, 2)
    val limited =
        case+ status of
        | GlyphPassCapacity() => true
        | GlyphPassContextSet() => true
        | GlyphPassContextRule() => true
        | GlyphPassContextAction() => true
        | GlyphPassSequence() => true
        | GlyphPassLigatureTable() => true
        | GlyphPassLigatureOffset() => true
        | GlyphPassLigatureRule() => true
        | GlyphPassApplied() => false
        | GlyphPassDomain() => false
        | GlyphPassReference() => false
    val ok =
        limited
            andalso ieq(visited, 0)
            andalso ieq(matches, 0)
            andalso ieq(a.core.glyph, 10)
            andalso ieq(c.core.glyph, 10)
    val () = glyph_run_dispose(r)
in
    (errors + test_miss(ok))
end

fun foreign_run_failed(): GlyphRun(1) = anth_die_box()

fun foreign(errors: &Nat >> _): GlyphRun(1) =
    case+ glyph_run_make(4, 128, 1, 1) of
    | ~GlyphRunRejected(e) => foreign_run_failed()
    | ~GlyphRunCreated(r) => glyph_run_substitute(run_test_take(
            glyph_run_append(
                r,
                @{glyph = 10, scalar = 97, sourceStart = 0, sourceEnd = 1, cluster = 0, mask = 1u}
            ),
            run_test_updated,
            errors
        ))

fun domain(b: !Buf, t: !OtReverseLookup, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val run = foreign(errors)
    val+ ~GlyphPassResult(r, status, visited, matches) =
        glyph_pass_reverse_t(b, t, m, run, @{kind = GlyphAll(), mask = 0u})
    val wrong =
        case+ status of
        | GlyphPassDomain() => true
        | GlyphPassApplied() => false
        | GlyphPassReference() => false
        | GlyphPassCapacity() => false
        | GlyphPassContextSet() => false
        | GlyphPassContextRule() => false
        | GlyphPassContextAction() => false
        | GlyphPassSequence() => false
        | GlyphPassLigatureTable() => false
        | GlyphPassLigatureOffset() => false
        | GlyphPassLigatureRule() => false
    val () = glyph_run_dispose(r)
in
    (errors + test_miss(wrong andalso ieq(visited, 0) andalso ieq(matches, 0)))
end

implement reverse_pass_rollback() = let
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val b = reverse_pass_table()
    val t = reverse_pass_parse(b)
    val errors = budget(b, t, m) + domain(b, t, m)
    val () = ot_reverse_lookup_dispose(t)
    and () = buf_free(b)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    errors
end

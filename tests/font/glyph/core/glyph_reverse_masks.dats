#include "font/glyph/core/glyph_reverse_test.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "font/opentype/lookup_holder/ot_reverse_lookup_holder.sats"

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

fun cleared{n:nat}(s: !GlyphStorage(n), at: GlyphNode(n)): void = let
    var core: GlyphCore = glyph_storage_core(s, at)
in
    glyph_storage_set_core(s, at, glyph_run_new_mask(core, 0u))
end

(* A node outside the run is a broken fixture: fail loudly. *)
fun mask(run: !GlyphRun(1), node: int): void = let
    val+ GlyphRun(phase, meta, s) = run
in
    case+ glyph_storage_node(s, airlock_int(node)) of
    | @{found = false, at = _} => anth_die_void()
    | @{found = true, at = at} => cleared(s, at)
end

fun masked(b: !Buf, t: !OtReverseLookup, m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val base = reverse_pass_run(2, errors)
    val () = mask(base, 1)
    val run = base
    val+ ~GlyphPassResult(r, status, visited, matches) =
        glyph_pass_reverse_t(b, t, m, run, @{kind = GlyphMasked(), mask = 1u})
    val first = glyph_run_query(r, 0)
    val ok = reverse_pass_ready(status) andalso ieq(matches, 1) andalso ieq(first.core.glyph, 11)
    val () = glyph_run_dispose(r)
in
    (errors + test_miss(ok))
end

fun marks(m: !GlyphMetadata): Nat = let
    var errors: Nat = 0
    val b = reverse_pass_table()
    val () = ot_fixture_put16(b, 2, 8)
    val t = reverse_pass_parse(b)
    val+ ~GlyphPassResult(r, status, visited, matches) = glyph_pass_reverse_t(
        b,
        t,
        m,
        ligation_test_run("000A 000C 000B", errors),
        @{kind = GlyphAll(), mask = 0u}
    )
    val first = glyph_run_query(r, 0)
    and mark = glyph_run_query(r, 1)
    val ok =
        reverse_pass_ready(status)
            andalso ieq(matches, 1)
            andalso ieq(first.core.glyph, 11)
            andalso ieq(mark.core.glyph, 12)
            andalso ieq(mark.core.sourceStart, 2)
    val () = glyph_run_dispose(r)
    and () = ot_reverse_lookup_dispose(t)
    and () = buf_free(b)
in
    (errors + test_miss(ok))
end

implement reverse_pass_masks() = let
    val mb = ligation_test_metadata_bytes()
    val m = ligation_test_metadata(mb)
    val b = reverse_pass_table()
    val t = reverse_pass_parse(b)
    val errors = masked(b, t, m) + marks(m)
    val () = ot_reverse_lookup_dispose(t)
    and () = buf_free(b)
    val () = glyph_metadata_dispose(m)
    and () = buf_free(mb)
in
    errors
end

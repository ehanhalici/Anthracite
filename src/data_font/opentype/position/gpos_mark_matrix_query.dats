#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_mark_shared_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix_types.sats"
staload "data_font/opentype/position/gpos_mark_matrix.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

fun missing(): GposMarkMatrixView =
    @{matched = false, mark = ot_anchor_missing(), target = ot_anchor_missing(), markClass = 0}

(* The target row is (target*classes+class): target and class are read from the font at query time,
   so the one run-time check is this row against the target cache; a miss is a visible no-match. *)
fun attached{a,t,i:nat | i < a}(
    marks: !OtAnchorCache(a, a),
    targets: !OtAnchorCache(t, t),
    mark: int(i),
    class: int,
    row0: int
): GposMarkMatrixView = let
    val row = airlock_int(row0)
in
    if row < 0 then
        missing()
    else if row >= ot_anchor_cache_count(targets) then
        missing()
    else let
        val c = ot_anchor_cache_get(targets, row)
        val found =
            case+ c.kind of
            | AnchorMissing() => false
            | AnchorPresent() => true
    in
        @{matched = found, mark = ot_anchor_cache_get(marks, mark), target = c, markClass = class}
    end
end

fun class_unbound(): GposMarkMatrixView = let
    val () = println!("event=gpos_mark_matrix status=rejected reason=mark_record_outside_image")
in
    missing()
end

(* The mark's record lies inside the mark array (its type), and the array lies in the first m
   bytes of the image it was parsed from: read with fewer, it is a logged no-match. *)
fun slots{m,a,g,t,i:nat | i < a}{nb:nat}(
    b: !BufN(nb),
    info: GposMarkInfoOf(m, a, g),
    marks: !OtAnchorCache(a, a),
    targets: !OtAnchorCache(t, t),
    mark: int(i),
    target: int
): GposMarkMatrixView = let
    val array = info.markArray
    val len = bufn_len(b)
in
    if info.image <= len then let
        val class = ot_u16_at(b, array, arith_add(2, arith_mul(4, mark)))
    in
        attached(marks, targets, mark, class, iadd(imul(target, info.classes), class))
    end else
        class_unbound()
end

(* The mark coverage (small) is searched first: a glyph that is not a mark (most of a Latin run)
   leaves before the base coverage (every base glyph) is searched. Both must match, so the order
   does not change the answer. *)
implement gpos_mark_matrix_query_n(b, table, mark, target) = let
    val+ GposMarkMatrix(domain, info, marks, targets) = table
    val s = ot_coverage_slot_n(b, info.marks, mark)
in
    if s.found then let
        val t = ot_coverage_index_n(b, info.targets, target)
    in
        if t.found then
            slots(b, info, marks, targets, s.at, t.index)
        else
            missing()
    end else
        missing()
end

implement gpos_mark_matrix_query(b, table, mark, target) = let
    val () = buf_index_borrow(b)
    val r = gpos_mark_matrix_query_n(b, table, mark, target)
    val () = buf_unindex_borrow(b)
in
    r
end

implement gpos_mark_matrix_dispose(table) = let
    val+ ~GposMarkMatrix(domain, info, marks, targets) = table
    val () = ot_anchor_cache_dispose(marks)
in
    ot_anchor_cache_dispose(targets)
end

implement gpos_mark_matrix_glyphs(table) = let
    val+ GposMarkMatrix(domain, info, marks, targets) = table
in
    info.glyphs
end

implement gpos_mark_matrix_target_n(b, table, glyph) = let
    val+ GposMarkMatrix(domain, info, marks, targets) = table
    val index = ot_coverage_index_n(b, info.targets, glyph)
in
    index.found
end

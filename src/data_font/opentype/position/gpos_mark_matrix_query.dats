#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "foundation/arith.sats"
#include "foundation/saturating.hats"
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
fun attached{a,t,i:nat | i < a}{r:int}(
    marks: !OtAnchorCache(a, a),
    targets: !OtAnchorCache(t, t),
    mark: int(i),
    class: int,
    row: int(r)
): GposMarkMatrixView =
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

(* target*classes+class, exact in 64 bits (an int times a uint16 plus a uint16) and held to the int
   range: a row past it is past every cache: a miss. *)
fn target_row{c:nat | c <= 65535}{v:nat | v <= 65535}(
    target: int,
    classes: int(c),
    class: int(v)
):<> I32 = let
    val [t:int] t = llint_of_any_int(target)
    prval pf = mul_make{t,c}()
    prval () = arith_mul_bound_lemma{2147483648,65535}(pf)
in
    i32_clamped(llint_add(llint_mul(t, g1int2int_int_llint(classes)), g1int2int_int_llint(class)))
end

(* The mark's record lies inside the mark array (its type), and the array lies in the first m bytes
   of the image the table was bound to: a proven read of any image of at least m bytes. *)
implement gpos_mark_matrix_query_bound{kind}{nb,m}(b, table, mark, target) = let
    val+ GposMarkMatrixAt(domain, info, marks, targets) = table
in
    let
        val s = ot_coverage_slot_bound{nb,m}(b, info.marks, mark)
    in
        if not(s.found) then
            missing()
        else let
            val t = ot_coverage_index_bound{nb,m}(b, info.targets, target)
        in
            if t.found then let
                val array = info.markArray
                val class = ot_u16_at(b, array, arith_add(2, arith_mul(4, s.at)))
            in
                attached(marks, targets, s.at, class, target_row(t.index, info.classes, class))
            end else
                missing()
        end
    end
end

implement gpos_mark_matrix_dispose_of(table) = let
    val+ ~GposMarkMatrixAt(domain, info, marks, targets) = table
    val () = ot_anchor_cache_dispose(marks)
in
    ot_anchor_cache_dispose(targets)
end

implement gpos_mark_matrix_target_bound{kind}{nb,m}(b, table, glyph) = let
    val+ GposMarkMatrixAt(domain, info, marks, targets) = table
    val index = ot_coverage_index_bound{nb,m}(b, info.targets, glyph)
in
    index.found
end

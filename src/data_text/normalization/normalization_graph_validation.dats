#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_graph_values.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"

(* A child at depth >= the parent's: the row's lengths are marked invalid (~1). *)
fn too_deep(accumulated: NormalizationRow, depth: NormCount):<> NormalizationRow =
    @{
        cp = accumulated.cp,
        ccc = accumulated.ccc,
        kind = accumulated.kind,
        offset = accumulated.offset,
        count = accumulated.count,
        depth = depth,
        canonical = ~1,
        compatibility = ~1,
        excluded = accumulated.excluded
    }

(* The accumulated row of the n children of the mapping words from i: the span of a row, inside the
   mapping words by the row's type. *)
fun children{m:nat | m <= SZ_MAX}{n,i:nat | i + n <= m} .<n>. (
    n: int(n),
    data: !NormalizationDataOf(m),
    i: int(i),
    depth: NormCount,
    accumulated: NormalizationRow
):<1> NormalizationRow =
    if n = 0 then
        accumulated
    else let
        val child = normalization_info_of{m}(data, normalization_mapping_at(data, i))
        val next =
            if child.depth < depth then
                normalization_graph_accumulate(accumulated, child)
            else
                too_deep(accumulated, depth)
    in
        children{m}(n - 1, data, i + 1, depth, next)
    end

fn final_matches(row: NormalizationRow, value: NormalizationRow):<1> bool = let
    val final = normalization_graph_finish(value)
in
    ieq(row.depth, final.depth)
        andalso ieq(row.canonical, final.canonical)
        andalso ieq(row.compatibility, final.compatibility)
end

fn graph_row_valid{m:nat | m <= SZ_MAX}(
    data: !NormalizationDataOf(m),
    row: NormalizationRowOf(m)
):<1> bool =
    if normalization_has_mapping(row.kind) then
        final_matches(
            row,
            children{m}(row.count, data, row.offset, row.depth, normalization_graph_initial(row))
        )
    else
        true

fun rows_valid{m:nat | m <= SZ_MAX}{r,i:nat | i <= r; r <= SZ_MAX}{lr:addr} .<r-i>. (
    data: !NormalizationDataOf(m),
    rows: !arrayptr(NormalizationRowOf(m), lr, r),
    r: int(r),
    i: int(i)
):<1> bool =
    if i >= r then
        true
    else let
        val row = arrayptr_get_at<NormalizationRowOf(m)>(rows, g1int2uint_int_size(i))
    in
        if graph_row_valid{m}(data, row) then
            rows_valid{m}{r,i + 1}(data, rows, r, i + 1)
        else
            false
    end

implement normalization_graph_valid(data) = let
    val+ NormalizationData{m}{r,p}(rows, _, _, _, _, r, _, _, _) = data
in
    rows_valid{m}{r,0}(data, rows, r, 0)
end

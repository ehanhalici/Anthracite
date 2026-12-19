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

(* The accumulated row of the n children of the mapping words from i (the span of a row: both its
   offset and its count are below SZ_MAX, so i + n fits an int); @(false, _) when a mapping word of
   the span is outside the table (the row is then not valid). *)
fun children{n,i:nat | i + n <= I32_MAX} .<n>. (
    n: int(n),
    data: !NormalizationData,
    i: int(i),
    depth: NormCount,
    accumulated: NormalizationRow
):<1> @(bool, NormalizationRow) =
    if n = 0 then
        @(true, accumulated)
    else let
        val word = normalization_mapping_read(data, i)
    in
        if word < 0 then
            @(false, accumulated)
        else let
            val child = normalization_info_of(data, word)
            val next =
                if ilt(child.depth, depth) then
                    normalization_graph_accumulate(accumulated, child)
                else
                    too_deep(accumulated, depth)
        in
            children(n - 1, data, i + 1, depth, next)
        end
    end

fn final_matches(row: NormalizationRow, value: NormalizationRow):<1> bool = let
    val final = normalization_graph_finish(value)
in
    ieq(row.depth, final.depth)
        andalso ieq(row.canonical, final.canonical)
        andalso ieq(row.compatibility, final.compatibility)
end

fn graph_row_valid(data: !NormalizationData, row: NormalizationRow):<1> bool =
    if not(normalization_has_mapping(row.kind)) then
        true
    else let
        val value =
            children(row.count, data, row.offset, row.depth, normalization_graph_initial(row))
    in
        value.0 andalso final_matches(row, value.1)
    end

fun rows{n,i:nat | i + n <= SZ_MAX} .<n>. (
    n: int(n),
    data: !NormalizationData,
    i: int(i)
):<1> bool =
    if n = 0 then
        true
    else let
        val row = normalization_row_at(data, i)
    in
        row.0 andalso graph_row_valid(data, row.1) andalso rows(n - 1, data, i + 1)
    end

implement normalization_graph_valid(data) = rows(normalization_row_total(data), data, 0)

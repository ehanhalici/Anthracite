#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_validation.sats"
staload "data_text/normalization/normalization_graph_values.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_data.sats"

(* The accumulated row of the children of a mapping span; @(false, _) when a mapping word of the span
   is outside the table (the row is then not valid). *)
fun children{n:nat} .<n>. (
    n: int(n),
    data: !NormalizationData,
    i: int,
    depth: int,
    accumulated: NormalizationRow
): @(bool, NormalizationRow) =
    if n = 0 then
        @(true, accumulated)
    else let
        val word = normalization_mapping_at(data, i)
    in
        if not(word.0) then
            @(false, accumulated)
        else let
            val child = normalization_info(data, word.1)
            val valid = ilt(child.depth, depth)
            val next =
                if valid then
                    normalization_graph_accumulate(accumulated, child)
                else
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
        in
            children(n - 1, data, iadd(i, 1), depth, next)
        end
    end

fun final_matches(row: NormalizationRow, value: NormalizationRow): bool = let
    val final = normalization_graph_finish(value)
in
    ieq(row.depth, final.depth)
        andalso ieq(row.canonical, final.canonical)
        andalso ieq(row.compatibility, final.compatibility)
end

fun graph_row_valid(data: !NormalizationData, row: NormalizationRow): bool =
    if not(normalization_has_mapping(row.kind)) then
        true
    else let
        val initial = normalization_graph_initial(row)
        val n = airlock_int(row.count)
    in
        if n < 0 then
            false
        else let
            val value = children(n, data, row.offset, row.depth, initial)
        in
            value.0 andalso final_matches(row, value.1)
        end
    end

fun rows{n:nat} .<n>. (n: int(n), data: !NormalizationData, i: int): bool =
    if n = 0 then
        true
    else let
        val row = normalization_row_at(data, i)
    in
        row.0 andalso graph_row_valid(data, row.1) andalso rows(n - 1, data, iadd(i, 1))
    end

implement normalization_graph_valid(data) = let
    val r = normalization_row_total(data)
in
    rows(r, data, 0)
end

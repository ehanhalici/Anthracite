#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_graph_values.sats"
staload "data_text/normalization/normalization_bounds.sats"
staload "data_text/normalization/normalization_row.sats"

fn depth_max(a: NormCount, b: NormCount):<> NormCount = if a >= b then a else b

implement normalization_graph_initial(row) = let
    val unmapped = not(normalization_has_mapping(row.kind))
    val canonical =
        if normalization_is_canonical(row.kind) then
            0
        else
            1
in
    @{
        cp = row.cp,
        ccc = row.ccc,
        kind = row.kind,
        offset = row.offset,
        count = row.count,
        depth = 0,
        canonical = canonical,
        compatibility = (if unmapped then 1 else 0),
        excluded = row.excluded
    }
end

implement normalization_graph_accumulate(parent, child) = let
    val canonical =
        if normalization_is_canonical(parent.kind) then
            normalization_count_sum_of(parent.canonical, child.canonical)
        else
            1
in
    @{
        cp = parent.cp,
        ccc = parent.ccc,
        kind = parent.kind,
        offset = parent.offset,
        count = parent.count,
        depth = depth_max(parent.depth, child.depth),
        canonical = canonical,
        compatibility = normalization_count_sum_of(parent.compatibility, child.compatibility),
        excluded = parent.excluded
    }
end

implement normalization_graph_finish(row) =
    @{
        cp = row.cp,
        ccc = row.ccc,
        kind = row.kind,
        offset = row.offset,
        count = row.count,
        depth = (
            if normalization_has_mapping(row.kind) then
                normalization_count_sum_of(row.depth, 1)
            else
                row.depth
        ): NormCount,
        canonical = row.canonical,
        compatibility = row.compatibility,
        excluded = row.excluded
    }

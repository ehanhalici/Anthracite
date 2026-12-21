(* What the room of a table holds past its records. *)
fn region_blank():<> DocRegion = @{owner = 0, fend = 2, offset = 0, kind = FR_PLAIN}

implement fold_table_make(room) =
    FoldTableOf(mem_array_make_elt<DocRegion>(i2sz(room), region_blank()), room, 0)

implement fold_table_free(regions) = let
    val+ ~FoldTableOf(rows, room, _) = regions
in
    mem_array_free(rows, i2sz(room))
end

implement fold_region_count(regions) = let
    val+ FoldTableOf(_, _, n) = regions
in
    n
end

implement fold_region_at(regions, i) = let
    val+ FoldTableOf(rows, _, _) = regions
in
    arrayptr_get_at<DocRegion>(rows, i2sz(i))
end

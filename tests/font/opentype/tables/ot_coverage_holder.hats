staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"

(* Test holder of the unbound coverage query: the stored descriptor is bound to the image once per query
   (span and rows inside); one that does not bind is logged and is a miss. *)
fun ot_coverage_index_n{n:nat}(b: !BufN(n), coverage: OtCoverageInfo, glyph: int): OtIndexOf = let
    val [m:int] len = bufn_len(b)
in
    case+ ot_coverage_bind{m}(len, coverage) of
    | ~None_vt() => let
            val () = println!("event=coverage status=rejected reason=descriptor_outside_image")
        in
            OT_INDEX_MISS
        end
    | ~Some_vt(bound) => ot_coverage_index_bound_at{n,m}(b, bound, airlock_int(glyph))
end

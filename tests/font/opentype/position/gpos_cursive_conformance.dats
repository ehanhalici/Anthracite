#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/position/gpos_anchor_cache_types.sats"
staload "data_font/opentype/position/gpos_anchor_cache.sats"
staload "data_font/opentype/position/gpos_cursive_types.sats"
staload "data_font/opentype/position/gpos_cursive.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/opentype/position/gpos_cursive_contracts.sats"

implement main0() = let
    val baseline = mem_live()
    val matches = gpos_cursive_test_matches()
    and malformed = gpos_cursive_test_errors()
    val stress = gpos_cursive_test_stress()
    val balanced = ieq(baseline, mem_live())
    val () = println!(
        "event=gpos_cursive_conformance match_errors=",
        matches,
        " malformed_errors=",
        malformed,
        " stress_errors=",
        stress,
        " ownership_balanced=",
        balanced
    )
    val errors = ((matches + malformed + stress) + test_miss(balanced))
in
    if igt(errors, 0) then exit(errors) else ()
end

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
#include "support/test_errors.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run.sats"
staload "font/glyph/run/glyph_run_contracts.sats"

implement main0() = let
    val baseline = mem_live()
    val basic = run_test_basic()
    and ligatures = run_test_ligatures()
    val positions = run_test_positions()
    and stress = run_test_stress()
    val balanced = ieq(baseline, mem_live())
    val () = println!(
        "event=glyph_run_conformance basic_errors=",
        basic,
        " ligature_errors=",
        ligatures,
        " position_errors=",
        positions,
        " stress_errors=",
        stress,
        " ownership_balanced=",
        balanced
    )
    val errors = basic + ligatures + positions + stress + test_miss(balanced)
in
    if igt(errors, 0) then exit(errors) else ()
end

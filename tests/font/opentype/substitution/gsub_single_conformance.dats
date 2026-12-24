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
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_font/opentype/substitution/gsub_single.sats"
staload "font/opentype/tables/opentype_fixture.sats"
staload "font/resources/font_fixture.sats"
staload "font/opentype/substitution/gsub_single_contracts.sats"

datatype TestMode =
      SyntheticSingles
    | FontSingles

fun fonts(mode: TestMode): int =
    case+ mode of
    | SyntheticSingles() => 0
    | FontSingles() =>
        single_test_font(argument_at(1), SingleLatin())
            + single_test_font(argument_at(2), SingleArabic())

fun run(mode: TestMode): int = let
    val baseline = mem_live()
    val formats = single_test_formats()
    val mutations = single_test_mutations()
    val stress = single_test_stress()
    val font_errors = fonts(mode)
    val balanced = ieq(mem_live(), baseline)
    val () = println!(
        "event=gsub_single_conformance format_errors=",
        formats,
        " mutation_errors=",
        mutations,
        " stress_errors=",
        stress,
        " font_errors=",
        font_errors,
        " ownership_balanced=",
        balanced
    )
in
    ((formats + mutations + stress + font_errors) + test_miss(balanced))
end

implement main0() = let
    val errors =
        if ieq(argument_count(), 1) then
            run(SyntheticSingles())
        else if ieq(argument_count(), 3) then
            run(FontSingles())
        else
            2
in
    if igt(errors, 0) then exit(errors) else ()
end

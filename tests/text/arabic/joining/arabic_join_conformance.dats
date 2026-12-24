#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
#include "./../../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/arabic/joining/arabic_join_types.sats"
staload "data_text/arabic/joining/arabic_join.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "text/arabic/joining/arabic_join_contracts.sats"

fun run(map: !PropertyMap(3)): Nat = let
    val plan = arabic_test_plan()
    val masks = arabic_test_masks()
    and examples = arabic_test_examples(map, plan)
    val boundaries = arabic_test_boundaries(map, plan)
    and rules = arabic_test_rules(map, plan)
    val stress = arabic_test_stress(map, plan)
    val () = arabic_mask_dispose(plan)
    val () = println!(
        "event=arabic_join_conformance mask_errors=",
        masks,
        " example_errors=",
        examples,
        " boundary_errors=",
        boundaries,
        " rule_errors=",
        rules,
        " stress_errors=",
        stress
    )
in
    masks + examples + boundaries + rules + stress
end

fun load(path: string): Nat =
    case+ property_load(text_file_read(path), JoiningProperty()) of
    | ~PropertyRejected(e) => 1
    | ~PropertyLoaded(map) => let
            val errors: Nat = run(map)
            val () = property_dispose(map)
        in
            errors
        end

implement main0() = let
    val before = mem_live()
    val errors = (
        if ieq(argument_count(), 2) then
            load(argument_at(1))
        else
            1
    ): Nat
    val balanced = ieq(before, mem_live())
    val () = println!("event=arabic_join_ownership buf_balanced=", balanced)
    val result: Nat = (errors + test_miss(balanced))
in
    if igt(result, 0) then exit(result) else ()
end

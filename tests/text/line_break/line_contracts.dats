#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "./../../support/test_compare.hats"
staload "mem.sats"
staload "airlock.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "text/line_break/line_contracts.sats"

fun with_emoji(map: !PropertyMap(4), width: !PropertyMap(5), category: !PropertyMap(6)): int =
    case+ unicode_load(text_file_read(argument_at(4))) of
    | ~UnicodeDataError() => 1
    | ~UnicodeLoaded(db) => let
            val units = line_contract_units(map, width, category, db)
            val stress = line_contract_stress(map, width, category, db)
            val d1: int = if property_dense_match(map) then 0 else 1
            val d2: int = if property_dense_match(width) then 0 else 1
            val d3: int = if property_dense_match(category) then 0 else 1
            val d4: int =
                if unicode_properties_dense_match(db) then
                    0
                else
                    1
            val dense: int = g0int_add(g0int_add(d1, d2), g0int_add(d3, d4))
            val () = unicode_dispose(db)
            val () = println!(
                "event=line_contracts units=15 errors=",
                units + stress,
                " dense_errors=",
                dense
            )
        in
            g0int_add(g0int_add(units, stress), dense)
        end

fun with_category(map: !PropertyMap(4), width: !PropertyMap(5)): int =
    case+ property_load(text_file_read(argument_at(3)), CategoryProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(category) => let
            val errors = with_emoji(map, width, category)
            val () = property_dispose(category)
        in
            errors
        end

fun with_width(map: !PropertyMap(4)): int =
    case+ property_load(text_file_read(argument_at(2)), EastAsianProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(width) => let
            val errors = with_category(map, width)
            val () = property_dispose(width)
        in
            errors
        end

fun run(): int =
    case+ property_load(text_file_read(argument_at(1)), LineProperty()) of
    | ~PropertyRejected(error) => 1
    | ~PropertyLoaded(map) => let
            val errors = with_width(map)
            val () = property_dispose(map)
        in
            errors
        end

implement main0() =
    if ine(argument_count(), 5) then
        exit(2)
    else let
        val baseline = mem_live()
        val errors = run()
        val balanced = ieq(mem_live(), baseline)
        val () = println!("event=line_contract_ownership balanced=", balanced)
    in
        if igt(errors, 0) orelse not(balanced) then
            exit(1)
        else
            ()
    end

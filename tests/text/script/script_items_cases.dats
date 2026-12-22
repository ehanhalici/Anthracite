#include "text/script/script_items_test.hats"
#include "./../../support/test_compare.hats"
#include "support/test_errors.hats"

fun compare{n:nat} .<n>. (
    left: int(n),
    items: !ScriptItems,
    expected: !Buf,
    index: Int,
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val actual = script_items_code_at(items, index)
        val code = script_source_tag(expected, index * 5, buf_len(expected))
    in
        compare(
            left - 1,
            items,
            expected,
            (index + 1),
            (errors + test_miss(ieq(actual.code, code)))
        )
    end

fun checked(items: ScriptItems, expected: string): Nat = let
    val b = script_items_test_bytes(expected)
    val count = ((buf_len(b) + 1) / 5)
    val errors: Nat =
        if ieq(script_items_count(items), count) then (let
            val n = airlock_int(count)
        in
            if n >= 0 then compare(n, items, b, 0, 0) else 1
        end) else
            1
    val () = script_items_dispose(items)
    and () = buf_free(b)
in
    errors
end

fun consumed(result: ScriptItemsRead, expected: string): Nat =
    case+ result of
    | ~ScriptItemsRejected(e) => 1
    | ~ScriptItemsAccepted(items) => checked(items, expected)

fun test(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    brackets: !BidiBrackets,
    value: string,
    expected: string
): Nat = let
    val b = script_items_test_bytes(value)
    val text = script_items_test_decode(b)
    val result = script_items_make(data, db, bidi, text, brackets)
    val () = scalar_dispose(text)
    and () = buf_free(b)
    val errors: Nat = consumed(result, expected)
    val () =
        if ieq(errors, 0) then
            ()
        else
            println!("event=script_item_case text=", value, " errors=", errors)
in
    errors
end

implement script_items_test_cases(data, db, bidi, brackets) =
    test(data, db, bidi, brackets, "aب", "Latn Arab")
        + test(
            data,
            db,
            bidi,
            brackets,
            "işğüöç أَب",
            "Latn Latn Latn Latn Latn Latn Latn Arab Arab Arab"
        )
        + test(data, db, bidi, brackets, "aְ", "Latn Latn")
        + test(data, db, bidi, brackets, "◌ְ", "Hebr Hebr")
        + test(data, db, bidi, brackets, "  ب", "Arab Arab Arab")
        + test(data, db, bidi, brackets, "ب،a", "Arab Arab Latn")
        + test(data, db, bidi, brackets, "a،ب", "Latn Arab Arab")
        + test(data, db, bidi, brackets, "aーア", "Latn Kana Kana")
        + test(data, db, bidi, brackets, "a (ب) a", "Latn Latn Latn Arab Latn Latn Latn")
        + test(
            data,
            db,
            bidi,
            brackets,
            "a (ب[γ]) a",
            "Latn Latn Latn Arab Arab Grek Arab Latn Latn Latn"
        )
        + test(data, db, bidi, brackets, "([a)γ]", "Latn Latn Latn Latn Grek Grek")
        + test(data, db, bidi, brackets, "ب\n  a", "Arab Arab Latn Latn Latn")
        + test(data, db, bidi, brackets, "ب(\n)a", "Arab Arab Arab Latn Latn")
        + test(data, db, bidi, brackets, "a", "Zzzz Latn")
        + test(data, db, bidi, brackets, "a‍ب", "Latn Latn Arab")
        + test(data, db, bidi, brackets, "", "")

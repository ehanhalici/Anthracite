#include "text/script/script_items_test.hats"
#include "./../../support/test_compare.hats"
#include "./../../support/test_bytes.hats"
#include "support/test_errors.hats"

fun append{n:nat} .<n>. (left: int(n), b: &Buf >> Buf, byte: int): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(b, test_byte(byte))
    in
        append(left - 1, b, byte)
    end

fun rows{n:nat} .<n>. (left: int(n), items: !ScriptItems, index: Int, code: int, errors: Nat): Nat =
    if left = 0 then
        errors
    else let
        val actual = script_items_code_at(items, index)
    in
        rows(left - 1, items, (index + 1), code, (errors + test_miss(ieq(actual.code, code))))
    end

fun nested(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    brackets: !BidiBrackets
): Nat = let
    var b: Buf = buf_make(65540)
    val () = append(WORD16_SIGN_BIT, b, 40)
    val () = buf_push(b, 216)
    and () = buf_push(b, 168)
    val () = append(WORD16_SIGN_BIT, b, 41)
    val () = buf_push(b, 97)
    val text = script_items_test_decode(b)
    val result = script_items_make(data, db, bidi, text, brackets)
    val () = scalar_dispose(text)
    and () = buf_free(b)
in
    case+ result of
    | ~ScriptItemsRejected(e) => 1
    | ~ScriptItemsAccepted(items) => let
            val errors: Nat = rows(65537, items, 0, 1098015074, 0)
            val last = script_items_code_at(items, 65537)
            val ok = ieq(last.code, 1281455214) andalso ieq(script_items_count(items), 65538)
            val () = script_items_dispose(items)
        in
            (errors + test_miss(ok))
        end
end

fun unmatched(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    brackets: !BidiBrackets
): Nat = let
    var b: Buf = buf_make(65540)
    val () = append(WORD16_SIGN_BIT, b, 40)
    val () = append(WORD16_SIGN_BIT, b, 93)
    val () = buf_push(b, 97)
    val text = script_items_test_decode(b)
    val result = script_items_make(data, db, bidi, text, brackets)
    val () = scalar_dispose(text)
    and () = buf_free(b)
in
    case+ result of
    | ~ScriptItemsRejected(e) => 1
    | ~ScriptItemsAccepted(items) => let
            val errors: Nat = rows(65537, items, 0, 1281455214, 0)
            val () = script_items_dispose(items)
        in
            errors
        end
end

implement script_items_test_stress(data, db, bidi, brackets) =
    nested(data, db, bidi, brackets) + unmatched(data, db, bidi, brackets)

#include "text/script/script_test.hats"
#include "support/test_errors.hats"

fun fixture(): BufN(40) = let
    val b = bufn_make(40)
    val () = bufn_set_len(b, 40)
    val () = bufn_set32(b, 0, SCRIPT_EXTENSIONS_MAGIC)
    and () = bufn_set32(b, 1, PROPERTY_VERSION)
    val () = bufn_set32(b, 2, 1)
    and () = bufn_set32(b, 3, 2)
    val () = bufn_set32(b, 4, 769)
    and () = bufn_set32(b, 5, 770)
    val () = bufn_set32(b, 6, 0)
    and () = bufn_set32(b, 7, 2)
    val () = bufn_set32(b, 8, 1098015074)
    and () = bufn_set32(b, 9, 1281455214)
in
    b
end

fun reject(b: Buf): Nat =
    case+ script_extensions_parse(b) of
    | ~ScriptExtensionsRejected(e) => 0
    | ~ScriptExtensionsAccepted(e) => let
            val () = script_extensions_dispose(e)
        in
            1
        end

fun changed{w:nat | w < 10}(word: int(w), value: int): Nat = let
    val b = fixture()
    val () = bufn_set32(b, word, airlock_int(value))
in
    reject(buf_index_close(b))
end

fun truncated{n:nat} .<n>. (left: int(n), size: int, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val b = buf_index_close(fixture())
        val sized = buf_set_len_checked(b, airlock_int(size))
        val r = (
            if sized then
                reject(b)
            else let
                val () = buf_free(b)
            in
                1
            end
        ): Nat
    in
        truncated(left - 1, (size + 1), (acc + r))
    end

fun bad_script(): Nat = let
    val b = bufn_make(28)
    val () = bufn_set_len(b, 28)
    val () = bufn_set32(b, 0, PROPERTY_MAGIC)
    and () = bufn_set32(b, 1, PROPERTY_VERSION)
    val () = bufn_set32(b, 2, 7)
    and () = bufn_set32(b, 3, 1)
    val () = bufn_set32(b, 5, UNICODE_MAX_SCALAR)
    val b = buf_index_close(b)
in
    case+ property_parse(b, ScriptProperty()) of
    | ~PropertyRejected(e) => 0
    | ~PropertyLoaded(m) => let
            val () = property_dispose(m)
        in
            1
        end
end

implement script_test_rejections() =
    truncated(40, 0, 0)
        + changed(0, 0)
        + changed(1, 170000)
        + changed(2, SIGNED_INT_MAX_VALUE)
        + changed(3, SIGNED_INT_MAX_VALUE)
        + changed(4, ~1)
        + changed(5, 1114112)
        + changed(6, 1)
        + changed(7, 0)
        + changed(7, 3)
        + changed(8, 1281455214)
        + changed(9, 1098015074)
        + changed(9, 0)
        + bad_script()

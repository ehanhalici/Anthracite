#include "text/script/script_test.hats"
staload "data_text/script/script_data_types.sats"
staload "data_text/script/script_data.sats"
staload "data_text/script/script_items_types.sats"
staload "data_text/script/script_items.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "text/script/script_items_contracts.sats"

fun script_items_test_decode_failed(): ScalarText = anth_die_box()

fun script_items_test_append(b: &Buf >> Buf, value: string, size: int): void = let
    val n = airlock_int(size)
in
    if n >= 0 then
        buf_append(b, c_str_ptr(value), n)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_length")
    in
        anth_die_void()
    end
end

fun script_items_test_bytes(value: string): Buf = let
    val count = c_strlen(value)
    var b: Buf = buf_make(airlock_int(iadd(count, 1)))
    val () = script_items_test_append(b, value, count)
in
    b
end

fun script_items_test_decode(b: !Buf): ScalarText =
    case+ text_decode(b, buf_len(b)) of
    | ~InvalidTextSpan() => script_items_test_decode_failed()
    | ~DecodedText(text) => text

#include "text/script/script_test.hats"
staload "foundation/arith.sats"
staload "data_text/script/script_data_types.sats"
staload "data_text/script/script_data.sats"
staload "data_text/script/script_items_types.sats"
staload "data_text/script/script_items.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "text/script/script_items_contracts.sats"

fun script_items_test_decode_failed(): ScalarText = anth_die_box()

fun script_items_test_bytes(value: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val count =
        (let
            val k = strlen_of(value)
        in
            if strlen_fits(k) then k else 0
        end): Sz
    var b: Buf = buf_make(count + 1)
    val () = buf_append(b, c_str_ptr(value), count)
in
    b
end

fun script_items_test_decode(b: !Buf): ScalarText =
    case+ text_decode(b, buf_len(b)) of
    | ~InvalidTextSpan() => script_items_test_decode_failed()
    | ~DecodedText(text) => text

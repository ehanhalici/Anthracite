staload "data_text/unicode/unicode_scalar.sats"
staload "foundation/arith.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/utf8/utf8.sats"

fun line_source_token(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    emoji: !UnicodeDb,
    cp: UnicodeScalar
):<1> LineToken
fun line_unbound_mark(token: LineToken):<> LineToken
(* The tokens of a text of k scalars; its value column is a size, so 4 * k <= SZ_MAX. *)
fn line_tokens_build{k:nat}(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    emoji: !UnicodeDb,
    text: !ScalarTextOf(k)
):<1> [4 * k <= SZ_MAX] LineTokensOf(k)

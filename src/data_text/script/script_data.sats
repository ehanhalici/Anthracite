staload "foundation/arith.sats"
staload "data_text/unicode/unicode_scalar.sats"
staload "data_text/source/text_source.sats"
staload "data_text/script/script_data_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"

fun script_data_check(s: !PropertyMap(7), e: !ScriptExtensions):<1> ScriptDataStatus
fun script_data_make(s: PropertyMap(7), e: ScriptExtensions):<1> ScriptDataRead
fun script_data_load(scripts: TextFileResult, extensions: TextFileResult):<1> ScriptDataRead
fun script_data_dispose(data: ScriptData):<1> void
fun script_data_set(data: !ScriptData, cp: UnicodeScalar):<1> ScriptSet
fun script_data_at{i:int}(data: !ScriptData, set: ScriptSet, index: int(i)):<> ScriptCode
fun script_data_contains(data: !ScriptData, set: ScriptSet, code: ScriptCode):<> bool
(* The tag count of the table, at least 1: a size whose four-byte words fit a size. *)
fun script_data_capacity(data: !ScriptData):<> [k:pos | 4 * k <= SZ_MAX] int(k)

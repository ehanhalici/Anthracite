staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"

fun script_code_valid{v:int}(code: int(v)):<> bool
fun script_code_implicit(code: ScriptCode):<> bool
(* The gate of the Script_Extensions file: the header, then every row and tag, read once into
   the typed table; the bytes stay the caller's. *)
fun script_extensions_of{c:nat | c <= SZ_MAX}(bytes: !BufN(c)): ScriptExtensionsRead
fun script_extensions_parse(bytes: Buf): ScriptExtensionsRead
fun script_extensions_load(input: TextFileResult): ScriptExtensionsRead
fun script_extensions_dispose(extensions: ScriptExtensions): void
(* Sparse Script_Extensions overrides; all missing entries inherit Script. *)
fun script_set(extensions: !ScriptExtensions, scripts: !PropertyMap(7), cp: int):<> ScriptSet
(* Member index of the set: an index outside 0..count-1 (or a span outside the table) reads code 0. *)
fun script_set_at{i:int}(extensions: !ScriptExtensions, set: ScriptSet, index: int(i)):<> ScriptCode
fun script_set_contains(extensions: !ScriptExtensions, set: ScriptSet, code: ScriptCode):<> bool

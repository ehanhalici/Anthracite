staload "data_text/script/script_data_types.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/script/script_types.sats"
staload "data_text/script/script_items_types.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_db.sats"
staload "data_text/bidi/bidi_bracket_data.sats"
staload "mem.sats"
staload "foundation/arith.sats"

(* Assign one resolved script per extended grapheme cluster. Common/Inherited
   resolve by surrounding candidate intersections, not Unicode-block heuristics.
   Paired brackets keep their enclosing script and reset at paragraph boundaries.
   This itemizes scripts; it does not shape, choose a font or reorder text. *)
fun script_items_make(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarText,
    brackets: !BidiBrackets
):<1> ScriptItemsRead
fun script_items_budget(
    data: !ScriptData,
    db: !UnicodeDb,
    bidi: !PropertyMap(2),
    text: !ScalarText,
    brackets: !BidiBrackets,
    remaining: &Nat >> Nat
):<1> ScriptItemsRead
(* The code of scalar index; 0 outside the stored codes. *)
fun script_items_code_at{i:int}(items: !ScriptItems, index: int(i)):<> ScriptCode
fun script_items_count(items: !ScriptItems):<> [n:nat] int(n)
(* The items of n scalars, each of no script (0), to be written with script_items_put_at. *)
fun script_items_blank{n:nat | 4 * n <= SZ_MAX}(count: int(n)):<1> ScriptItemsOf(n)
fun script_items_put_at{n,i:nat | i < n}(
    items: !ScriptItemsOf(n),
    index: int(i),
    code: ScriptCode
):<!wrt> void
fun script_items_dispose(items: ScriptItems):<1> void

staload "mem.sats"
staload "foundation/arith.sats"
staload "data_text/unicode/unicode_property.sats"

(* ISO 15924 four-byte identifiers are serialized data, not execution modes. *)
typedef ScriptCode = @{
    code = int
}

datatype ScriptSetKind =
      ScriptSingleton
    | ScriptExplicitSet

(* offset and count are the tag span of an explicit set as the table stores them (count 1 for a
   singleton). A set is a plain record that any caller can build, so a reader compares its span
   with the table before it reads a tag. *)
typedef ScriptSet = @{
    kind = ScriptSetKind,
    script = ScriptCode,
    offset = I32,
    count = I32
}

(* The most rows and tags a table of at most SZ_MAX bytes holds: (SZ_MAX - 16) / 16 and
   (SZ_MAX - 16) / 4 (the file is a 4-word header, n rows of 4 words, then m tag words). *)
stadef SCRIPT_EXTENSIONS_ROWS_MAX = 67108862
stadef SCRIPT_EXTENSIONS_TAGS_MAX = 268435451

(* One row of a table of m tags: its scalars first..last (below UNICODE_SCALAR_LIMIT) and its
   tags start..start+size-1, a non-empty span inside the m tags. *)
typedef ScriptExtensionRow(m:int) = [f,l,o,s:nat | f <= l; l < 1114112; 0 < s; o + s <= m] @{
    first = int(f),
    last = int(l),
    start = int(o),
    size = int(s)
}

(* A tag of the table: a valid explicit ISO 15924 code, so a positive word. *)
typedef ScriptTag = [t:pos] int(t)

(* The Script_Extensions table, parsed once at the gate (script_extensions_parse and
   script_extensions_of): n rows and m tags in typed arrays, so a reader takes every range back
   from the element types with no check. The gate also checks what no type carries: the rows
   are sorted and disjoint, their spans follow one another from tag 0 to tag m, and the tags of
   a row strictly increase; a lookup relies on that order for its answer, never for a bound. *)
datavtype ScriptExtensions =
    {n,m:nat |
        n <= SCRIPT_EXTENSIONS_ROWS_MAX;
        m <= SCRIPT_EXTENSIONS_TAGS_MAX
    }{lr,lt:addr} ScriptExtensions of (
        arrayptr(ScriptExtensionRow(m), lr, n),
        arrayptr(ScriptTag, lt, m),
        int(n),
        int(m)
    )

datavtype ScriptExtensionsRead =
      ScriptExtensionsAccepted of ScriptExtensions
    | ScriptExtensionsRejected of PropertyError

macdef SCRIPT_EXTENSIONS_MAGIC = 1095975768
macdef SCRIPT_COMMON = 1517910393
macdef SCRIPT_INHERITED = 1516858984
macdef SCRIPT_UNKNOWN = 1517976186

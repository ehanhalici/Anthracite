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

(* Header (4 words), n rows of 4 words (first, last, start, size), then m tag
   words; the capacity index c covers all of it, so every row and tag read is
   at a proven word offset. *)
datavtype ScriptExtensions =
    {c,n,m:nat | c <= SZ_MAX; 16 + 16 * n + 4 * m <= c} ScriptExtensions of (
        BufN(c),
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

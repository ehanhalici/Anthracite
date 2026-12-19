staload "data_text/source/text_source.sats"
staload "mem.sats"
staload "data_text/unicode/unicode_property.sats"

(* The outcome of reading a property source file into the dense table: every row valid, the file
   not read (the reader's error), or a row that is not a valid range of the domain. *)
datatype PropertySourceRead =
    | PropertySourceLoaded of ()
    | PropertySourceUnreadable of ()
    | PropertySourceInvalid of ()

(* The rows of input, applied to the dense table of every scalar (4 bytes per scalar). *)
fun property_source_read{kind:int}{d:nat | 4 * 1114112 <= d}(
    domain: PropertyDomain(kind),
    input: TextFileResult,
    dense: !BufN(d)
):<1> PropertySourceRead

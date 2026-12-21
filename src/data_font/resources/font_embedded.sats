staload "data_text/source/text_source.sats"
staload "data_font/resources/font.sats"

(* Faces linked into the executable. A face is addressed by its reference
   "embedded:<name>" wherever a font path is accepted, so worker threads reload
   it through the same loaders as a file. Indexes follow the case-insensitive
   name order fixed at build time. *)
(* The same bound as a value, for the one run-time test that admits a count. *)
macdef EMBEDDED_FONTS_MAX_VALUE = 67108863

(* Number of faces in the table; fixed when the executable is built. *)
fun embedded_font_count():<1> [n:nat | n <= EMBEDDED_FONTS_MAX] int(n)

(* The place of a face in the table. *)
typedef EmbeddedFace = natLt(EMBEDDED_FONTS_MAX)

(* The reference and the bare name of face index: the table's own strings, with their length. *)
fun embedded_font_ref(index: EmbeddedFace):<> [n:nat] string(n)
fun embedded_font_name(index: EmbeddedFace):<> [n:nat] string(n)
fun embedded_font_default_ref():<> string
fun embedded_font_is_ref(path: string):<> bool
(* Table index of face_ref: >= 0 when found, ~1 when no embedded face has that reference. *)
fun embedded_font_find(face_ref: string):<1> [r:int | r >= ~1] int(r)
(* Copies the face image into an owned buffer. *)
fun embedded_font_read(face_ref: string):<1> TextFileResult

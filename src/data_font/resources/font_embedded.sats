staload "mem.sats"
staload "data_font/resources/font.sats"

(* Files linked into the executable: the faces, and in a program that is one file by itself
   (cmake/Musl.cmake) every other file it reads at start. A face is addressed by its reference
   "embedded:<name>" wherever a font path is accepted, so worker threads reload
   it through the same loaders as a file. Indexes follow the case-insensitive
   name order fixed at build time; the other files come after the faces. *)
(* The same bound as a value, for the one run-time test that admits a count. *)
macdef EMBEDDED_FONTS_MAX_VALUE = 67108863

(* Whether the table states a count it can have: from 0 to EMBEDDED_FONTS_MAX. *)
datatype EmbeddedTable =
    | EmbeddedTableRead
    | EmbeddedTableRefused

(* Number of faces in the table, fixed when the executable is built; a refused table has none. *)
typedef EmbeddedCount = [n:nat | n <= EMBEDDED_FONTS_MAX] @{
    faces = int(n),
    table = EmbeddedTable
}

fun embedded_font_count():<> EmbeddedCount

(* The place of a face in the table. *)
typedef EmbeddedFace = natLt(EMBEDDED_FONTS_MAX)

(* The reference and the bare name of face index: the table's own strings, with their length. *)
fun embedded_font_ref(index: EmbeddedFace):<> [n:nat] string(n)
fun embedded_font_name(index: EmbeddedFace):<> [n:nat] string(n)
fun embedded_font_default_ref():<> string
fun embedded_font_is_ref(path: string):<> bool
(* Table index of face_ref: >= 0 when found, ~1 when no embedded face or file has that reference. *)
fun embedded_font_find(face_ref: string):<1> [r:int | r >= ~1] int(r)

(* A face image, or the bytes of another file, copied into an owned buffer, or why there is none: nothing
   has the reference, the table is refused, or the table states a negative size. *)
datavtype EmbeddedRead =
    | EmbeddedImage of (Buf)
    | EmbeddedAbsent of ()
    | EmbeddedNoTable of ()
    | EmbeddedNegativeSize of ()

fun embedded_font_read(face_ref: string):<1> EmbeddedRead

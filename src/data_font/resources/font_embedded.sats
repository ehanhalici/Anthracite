staload "data_text/source/text_source.sats"

(* Faces linked into the executable. A face is addressed by its reference
   "embedded:<name>" wherever a font path is accepted, so worker threads reload
   it through the same loaders as a file. Indexes follow the case-insensitive
   name order fixed at build time. *)
(* Number of faces in the table; fixed when the executable is built. *)
fun embedded_font_count(): [n:nat] int(n)
fun embedded_font_ref(index: int): string
fun embedded_font_name(index: int): string
fun embedded_font_default_ref(): string
fun embedded_font_is_ref(path: string): bool
(* Table index of face_ref: >= 0 when found, ~1 when no embedded face has that reference. *)
fun embedded_font_find(face_ref: string): [r:int | r >= ~1] int(r)
(* Copies the face image into an owned buffer. *)
fun embedded_font_read(face_ref: string): TextFileResult

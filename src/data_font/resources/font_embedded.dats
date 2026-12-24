#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "os/cstr.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"
staload "data_font/resources/font_embedded_c.sats"

(* The table size is a build-time constant. A count that is negative or past EMBEDDED_FONTS_MAX is
   refused, whichever side it is out on, and read as no faces. *)
fn count_refused():<> EmbeddedCount = @{faces = 0, table = EmbeddedTableRefused()}

(* The files of the table, the faces and the others. *)
fn table_files():<> EmbeddedCount = let
    val n = int_of_llint(llint_of_any_int(embedded_total_c()))
in
    if n < 0 then
        count_refused()
    else if n > EMBEDDED_FONTS_MAX_VALUE then
        count_refused()
    else
        @{faces = n, table = EmbeddedTableRead()}
end

implement embedded_font_count() = let
    val files = table_files()
    val n = int_of_llint(llint_of_any_int(EMBEDDED_FACES))
in
    if n < 0 then
        count_refused()
    else if n > files.faces then
        count_refused()
    else
        @{faces = n, table = files.table}
end

implement embedded_font_ref(index) = embedded_ref_at_c(index)

implement embedded_font_name(index) = embedded_name_at_c(index)

implement embedded_font_default_ref() = embedded_default_c()

implement embedded_font_is_ref(path) = embedded_has_prefix_c(path)

fun find_from{n,i:nat | i + n <= EMBEDDED_FONTS_MAX} .<n>. (
    rem: int(n),
    face_ref: string,
    index: int(i)
):<1> [r:int | r >= ~1] int(r) =
    if rem = 0 then
        ~1
    else if cstr_same(embedded_ref_at_c(index), face_ref) then
        index
    else
        find_from(rem - 1, face_ref, index + 1)

implement embedded_font_find(face_ref) = find_from((table_files()).faces, face_ref, 0)

fn copy_face(index: Nat):<1> EmbeddedRead = let
    val size = int_of_llint(llint_of_any_int(embedded_bytes_at_c(index)))
in
    if size >= 0 then let
        (* room for the 0 buf_append puts after the bytes: without it the buffer would grow to twice the size *)
        val room = (if size < SZ_MAX_VALUE then size + 1 else size): Nat
        var image = buf_make(room)
        val () = buf_append(image, embedded_begin_at_c(index), size)
    in
        EmbeddedImage(image)
    end else
        EmbeddedNegativeSize()
end

implement embedded_font_read(face_ref) = let
    val total = table_files()
in
    case+ total.table of
    | EmbeddedTableRefused() => EmbeddedNoTable()
    | EmbeddedTableRead() => let
            val index = find_from(total.faces, face_ref, 0)
        in
            if index < 0 then
                EmbeddedAbsent()
            else
                copy_face(index)
        end
end

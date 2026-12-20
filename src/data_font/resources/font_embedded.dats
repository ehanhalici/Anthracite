#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "os/cstr.sats"
staload "data_text/source/text_source.sats"
staload "effect/need.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_embedded.sats"
staload "data_font/resources/font_embedded_c.sats"

(* The table size is a build-time constant. A count that is negative or past EMBEDDED_FONTS_MAX is
   rejected visibly (the negative_count line, whichever side it is out on) and read as no faces. *)
fn count_refused():<1> int(0) = let
    val () = println!("event=embedded_font_count status=rejected reason=negative_count")
in
    0
end

implement embedded_font_count() = let
    val n = int_of_llint(llint_of_any_int(embedded_total_c()))
in
    if n < 0 then
        count_refused()
    else if n > EMBEDDED_FONTS_MAX_VALUE then
        count_refused()
    else
        n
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
    else if ieq(c_strcmp(embedded_ref_at_c(index), face_ref), 0) then
        index
    else
        find_from(rem - 1, face_ref, index + 1)

implement embedded_font_find(face_ref) = find_from(embedded_font_count(), face_ref, 0)

fn copy_face(index: int):<1> TextFileResult = let
    val size = int_of_llint(llint_of_any_int(embedded_bytes_at_c(index)))
in
    if size >= 0 then let
        var image = buf_make(size)
        val () = buf_append(image, embedded_begin_at_c(index), size)
    in
        TextFile(image)
    end else let
        val () = println!("event=embedded_font_read status=rejected reason=negative_size")
    in
        TextFileError(IngressOutOfRange())
    end
end

implement embedded_font_read(face_ref) = let
    val index = embedded_font_find(face_ref)
in
    if ilt(index, 0) then
        TextFileError(IngressMissing())
    else
        copy_face(index)
end

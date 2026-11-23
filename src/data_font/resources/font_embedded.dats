#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "os/fs.sats"
staload "data_text/source/text_source.sats"
staload "data_font/resources/font_embedded.sats"
staload "data_font/resources/font_embedded_c.sats"


implement embedded_font_count() = embedded_total_c()
implement embedded_font_ref(index) = embedded_ref_at_c(index)
implement embedded_font_name(index) = embedded_name_at_c(index)
implement embedded_font_default_ref() = embedded_default_c()
implement embedded_font_is_ref(path) = embedded_has_prefix_c(path)

fun find_from {n:nat} .<n>. (rem: int(n), face_ref: string, index: int): int =
  if rem = 0 then ~1
  else if ieq(c_strcmp(embedded_ref_at_c(index), face_ref), 0) then index
  else find_from(rem - 1, face_ref, iadd(index, 1))

implement embedded_font_find(face_ref) = find_from(airlock_nat(embedded_total_c()), face_ref, 0)

fun copy_face(index: int): TextFileResult = let
  val size = embedded_bytes_at_c(index)
  var image = buf_make(size)
  val () = buf_append(image, embedded_begin_at_c(index), airlock_nat(size))
in TextFile(image) end

implement embedded_font_read(face_ref) = let
  val index = embedded_font_find(face_ref)
in
  if ilt(index, 0) then TextFileError(index) else copy_face(index)
end

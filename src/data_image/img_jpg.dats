#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* JPEG algorithms translated from stb_image v2.29 by Sean Barrett and
   contributors. Original copyright and MIT/public-domain notices: vendor/stb. *)

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/fs.sats"
staload "core_render/render.sats"
staload "data_image/img_common.sats"
staload "data_image/img_jpg.sats"

#include "data_image/private/img_jpg/stb_jpg_constants.hats"
#include "data_image/private/img_jpg/stb_jpg_tables.hats"
#include "data_image/private/img_jpg/stb_jpg_idct.hats"
#include "data_image/private/img_jpg/stb_jpg_huffman.hats"
#include "data_image/private/img_jpg/stb_jpg_markers.hats"
#include "data_image/private/img_jpg/stb_jpg_scan.hats"
#include "data_image/private/img_jpg/stb_jpg_resample.hats"
#include "data_image/private/img_jpg/jpeg_color.hats"
#include "data_image/private/img_jpg/stb_jpg_decode.hats"
#include "data_image/private/img_jpg/jpg_byte_1.hats"

(* The decoder reads an owned copy of the borrowed input, indexed by its
   capacity; bytes outside it read as 0. *)
fun jpg_copy_in(src: !Buf): Buf = let
  val cap = buf_cap(src)
  var cp: Buf = buf_make(cap)
  val () = buf_copy_range(cp, 0, src, 0, cap)
  val () = buf_set_len(cp, buf_len(src))
in
  cp
end

implement decode_jpg(src, wout, hout) = let
  val nsrc = buf_len(src)
  val [c:int] cp = buf_index_open(jpg_copy_in(src))
  val res = stbi_jpeg_decode_entry(cp, nsrc, wout, hout)
  val () = bufn_free(cp)
in
  res
end

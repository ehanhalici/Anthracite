#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

(* JPEG algorithms translated from stb_image v2.29 by Sean Barrett and
   contributors. Original copyright and MIT/public-domain notices: vendor/stb. *)

staload "mem.sats"
staload "foundation/arith.sats"
staload "airlock.sats"
staload "flag.sats"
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
#include "data_image/private/img_jpg/make_jpg.hats"

(* The decoder reads an owned copy of the borrowed input, indexed by its
   capacity; bytes outside it read as 0. *)
fn jpg_copy_in(src: !Buf):<1> Buf = buf_clone(src, 1)

implement decode_jpg_sized(src) = let
    val nsrc = buf_len(src)
    val [c:int] cp = buf_index_open(jpg_copy_in(src))
    val res = stbi_jpeg_decode_entry(cp, nsrc)
    val () = bufn_free(cp)
in
    res
end

(* The size faces of the verdict: 0 x 0 for a rejection. *)
implement decode_jpg(src, wout, hout) =
    case+ decode_jpg_sized(src) of
    | ~DecodedPixels(w, h, px) => let
            val () = wout := w
            val () = hout := h
        in
            px
        end
    | ~DecodedRejected(px) => let
            val () = wout := 0
            val () = hout := 0
        in
            px
        end

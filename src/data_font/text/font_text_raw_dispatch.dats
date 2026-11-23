#include "data_font/private/font_text_internal.hats"
staload "data_font/text/private/font_text_dispatch.sats"
staload "data_font/text/font_text_draw.sats"
fun drawn(f: !Font,r: !Rend,source: Buf,n: int,x: int,y: int,color: uint): [w:nat] int(w) = let
  val result=font_text_draw(f,r,source,n,x,y,color) val ()=buf_free(source)
in font_text_result_pixels(result) end
fun measured(f: !Font,source: Buf,n: int): [w:nat] int(w) = let
  val result=font_text_width(f,source,n) val ()=buf_free(source)
in font_text_result_pixels(result) end
implement font_draw(f,r,x,y,p,n,color) = if font_text_active(f) then
  (case+ font_text_raw_source(p,n) of
    | ~FontTextSourceRejected() => font_text_source_rejected()
    | ~FontTextSourceReady(source) => drawn(f,r,source,n,x,y,color)) else font_text_inactive()
implement font_width(f,r,p,n) = if font_text_active(f) then
  (case+ font_text_raw_source(p,n) of
    | ~FontTextSourceRejected() => font_text_source_rejected()
    | ~FontTextSourceReady(source) => measured(f,source,n)) else font_text_inactive()
extern fun text_active_export(f: !Font): int = "ext#anth_font_text_active"
implement text_active_export(f) = if font_text_active(f) then 1 else 0
implement font_text_inactive() = let
  val () = println!("event=font_text status=failed reason=no_native_session")
in 0 end

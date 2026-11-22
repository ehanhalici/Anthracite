staload "mem.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_types.sats"
staload "core_render/render.sats"
fun font_text_result_pixels(result: FontTextResult): int
(* A source copy for a draw or width request: a negative length, or a slice outside the buffer, is rejected
   (reported and answered as a failed request), never a clamped or empty source. *)
datavtype FontTextSource = FontTextSourceReady of Buf | FontTextSourceRejected of ()
fun font_text_raw_source(p: ptr,length: int): FontTextSource
fun font_text_slice_source(b: !Buf,start: int,length: int): FontTextSource
fun font_text_source_rejected(): int
fun font_text_draw_baseline(f: !Font,r: !Rend,b: !Buf,length: int,x: double,baseline: double,color: uint): FontTextResult
fun font_text_scaled_buffer(f: !Font,r: !Rend,x: int,y: int,b: !Buf,n: int,color: uint,num: int,den: int): int
(* Text is drawn and measured only by the native engine; a Font without a
   text session here is a startup contract violation (no unshaped fallback). *)
fun font_text_inactive(): int

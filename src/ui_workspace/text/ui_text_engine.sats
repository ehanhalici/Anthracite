staload "data_font/resources/font.sats"
staload "mem.sats"
fun ui_text_engine_title(f: !Font): string
(* The pixel-based direction code of the first length bytes of b (positive: right-to-left layout);
   0 when the font has no native text engine active. *)
fun ui_text_line_direction_code(f: !Font,b: !Buf,length: int): [c:nat] int(c)

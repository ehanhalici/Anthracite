#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "airlock.sats"
staload "data_font/resources/font.sats"
staload "core_runtime/text_engine_startup.sats"
implement workspace_arabic_font_start(f) = let val path=workspace_arabic_font_path()
in if font_use_fallback_file(f,path) then let
  val ()=println!("event=text_font role=arabic_fallback status=ready path=",path)
  in true end
  else let val ()=println!("event=text_font role=arabic_fallback status=failed path=",path)
  in false end end
(* Emoji the primary, Arabic and symbol faces lack (monochrome outlines): a missing emoji face
   is reported once and its glyphs stay visibly missing. *)
implement workspace_emoji_font_start(f) = let val path=workspace_emoji_font_path()
in if font_use_emoji_file(f,path) then println!("event=text_font role=emoji_fallback status=ready path=",path)
  else println!("event=text_font role=emoji_fallback status=unavailable path=",path) end
(* Symbols the primary and Arabic faces lack (Greek, math letters): a missing symbol face is
   reported once and its glyphs stay visibly missing. *)
implement workspace_symbol_font_start(f) = let val path=workspace_symbol_font_path()
in if font_use_symbol_file(f,path) then println!("event=text_font role=symbol_fallback status=ready path=",path)
  else println!("event=text_font role=symbol_fallback status=unavailable path=",path) end

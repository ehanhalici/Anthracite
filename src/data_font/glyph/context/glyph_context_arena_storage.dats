#include "data_font/glyph/context/glyph_context_arena_internal.hats"
(* Invariant: arena ids come from the arena itself and the maximum is a compile-time engine constant. *)
fun arena_invariant(): int = anth_die_int()
implement glyph_context_arena_make(maximum) =
  if ilt(maximum,0) orelse igt(maximum,idiv(MAX_REC_FUEL,16)) then let val failed=arena_invariant()
    in GlyphContextArena(buf_index_open(buf_make(0)),0,failed) end
  else GlyphContextArena(buf_index_open(buf_make(imul(imin(maximum,64),8))),0,maximum)
implement glyph_context_arena_dispose(arena) = let val+ ~GlyphContextArena(rows,used,maximum)=arena in bufn_free(rows) end
implement glyph_context_arena_reset(arena) = let val+ ~GlyphContextArena(rows,used,maximum)=arena
  val ()=bufn_set_len(rows,0)
in arena := GlyphContextArena(rows,0,maximum) end
implement glyph_context_arena_valid(arena,id) = let val+ GlyphContextArena(rows,used,maximum)=arena
in ige(id,0) andalso ilt(id,used) end
(* A slot id is parsed once against the row count; its two words are then proven. *)
fun slot_word{c,u:nat | 8*u <= c}(rows: !BufN(c),used: int(u),id: int,field: natLt(2)): int = let val i=airlock_int(id)
in if i >= 0 then (if i < used then bufn_get32(rows,i+i+field) else arena_invariant()) else arena_invariant() end
implement glyph_context_arena_value(arena,id) = let val+ GlyphContextArena(rows,used,maximum)=arena
in slot_word(rows,used,id,0) end
implement glyph_context_arena_next(arena,id) = let val+ GlyphContextArena(rows,used,maximum)=arena
in slot_word(rows,used,id,1) end
implement glyph_context_arena_link(arena,id,next) = let val+ GlyphContextArena(rows,used,maximum)=arena
  val i=airlock_int(id)
in if not(glyph_context_arena_valid(arena,id)) orelse (ine(next,~1) andalso not(glyph_context_arena_valid(arena,next)))
  then let val failed=arena_invariant() in seen_int(failed) end
  else if i >= 0 then (if i < used then bufn_set32(rows,i+i+1,next) else ()) else () end

#include "data_font/glyph/substitution/glyph_substitution_stack_internal.hats"
(* A nesting maximum outside 1..limit leaves a one-frame stack that admits no nesting: glyph_substitution_stack_reserve
   then answers GlyphPassCapacity for every deeper frame. *)
fun sized{n:pos}(size: int(n),maximum: int): GlyphSubstitutionStack =
  GlyphSubstitutionStack(arrayptr_make_elt<GlyphSubstitutionFrame>(i2sz(size),glyph_substitution_frame_empty()),size,maximum)
implement glyph_substitution_stack_make(maximum) = let
  val bytes=g0uint2int_size_int(sizeof<GlyphSubstitutionFrame>)
  val limit=idiv(MAX_REC_FUEL,imul(bytes,2))
in if ilt(maximum,1) orelse igt(maximum,limit) then sized(1,0)
  else sized(airlock_pos(imin(maximum,64)),maximum) end
implement glyph_substitution_stack_get(stack,index) = let val+ GlyphSubstitutionStack(rows,n,maximum)=stack
in arrayptr_get_at<GlyphSubstitutionFrame>(rows,i2sz(airlock_below(index,n))) end
implement glyph_substitution_stack_set(stack,index,value) = let val+ GlyphSubstitutionStack(rows,n,maximum)=stack
in arrayptr_set_at<GlyphSubstitutionFrame>(rows,i2sz(airlock_below(index,n)),value) end
implement glyph_substitution_stack_dispose(stack) = let val+ ~GlyphSubstitutionStack(rows,n,maximum)=stack
in arrayptr_free(rows) end

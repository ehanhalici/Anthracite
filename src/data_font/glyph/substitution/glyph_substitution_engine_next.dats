#include "data_font/glyph/substitution/glyph_substitution_engine_internal.hats"
fun walk{n,f:nat} .<f>. (left: int(f),s: !GlyphStorage(n),meta: GlyphRunMeta,node: GlyphLink(n),
  remaining: &int >> int): GlyphContextNode =
  if node < 0 then @{status=GlyphPassApplied(),node= ~1}
  else if left = 0 then @{status=GlyphPassReference(),node= ~1}
  else if ige(node,meta.used) then @{status=GlyphPassReference(),node= ~1} else let
    val links=glyph_storage_links(s,node)
  in case+ links.life of | GlyphLive() => @{status=GlyphPassApplied(),node=node}
    | GlyphVacant() => @{status=GlyphPassReference(),node= ~1}
    | GlyphRemoved() => if ile(remaining,0) then @{status=GlyphPassCapacity(),node= ~1} else let
      val ()=remaining := isub(remaining,1)
    in walk(left-1,s,meta,links.next,remaining) end end
implement glyph_substitution_next(run,node,remaining) = let val+ GlyphRun(phase,meta,s)=run in
  case+ glyph_storage_link(s,node) of
  | ~GlyphLinkEnd() => @{status=GlyphPassApplied(),node= ~1}
  | ~GlyphLinkAt(first) => let val fuel=airlock_int(meta.used) in
    if fuel >= 0 then walk(fuel,s,meta,first,remaining)
    else let val ()=println! ("event=glyph_substitution_next status=rejected reason=negative_used")
      in @{status=GlyphPassReference(),node= ~1} end end
  | ~GlyphLinkBad() => @{status=GlyphPassReference(),node= ~1} end

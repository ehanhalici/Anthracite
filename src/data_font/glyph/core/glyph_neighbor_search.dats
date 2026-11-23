#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/run/glyph_run_storage.sats"
staload "data_font/glyph/run/glyph_run_work.sats"
staload "data_font/glyph/core/glyph_metadata_types.sats"
staload "data_font/glyph/core/glyph_metadata.sats"
staload "data_font/glyph/core/glyph_neighbor_types.sats"
staload "data_font/glyph/core/glyph_neighbor_work.sats"
fun neighbor_invariant(): GlyphNeighbor = @{status=NeighborNode(),node= ~1,core=glyph_core_empty()}
fun adjacent{n:nat}(s: !GlyphStorage(n),node: GlyphNode(n),travel: GlyphTravel): GlyphLink(n) = let
  val links=glyph_storage_links(s,node)
in case+ travel of | GlyphForward() => links.next | GlyphBackward() => links.previous end
fun search{n,k:nat} .<k>. (left: int(k),b: !Buf,m: !GlyphMetadata,s: !GlyphStorage(n),meta: GlyphRunMeta,
  f: OtLookupFlags,set: int,node: GlyphLink(n),travel: GlyphTravel): GlyphNeighbor =
  if node < 0 then glyph_neighbor_empty(NeighborEnd())
  else if left = 0 then neighbor_invariant()
  else case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => neighbor_invariant()
  | ~GlyphNodeAt(at) => let val core=glyph_storage_core(s,at)
  in if glyph_metadata_allows_core(b,m,f,set,core) then @{status=NeighborFound(),node=node,core=core}
    else search(left-1,b,m,s,meta,f,set,adjacent(s,at,travel),travel) end
implement glyph_neighbor_search(b,m,s,meta,f,set,node,travel) =
  case+ glyph_run_live(s,meta,node) of
  | ~GlyphNodeAbsent() => glyph_neighbor_empty(NeighborNode())
  | ~GlyphNodeAt(at) => let val live=airlock_int(meta.live) in
    if live < 0 then let val ()=println! ("event=glyph_neighbor status=rejected reason=negative_live")
      in glyph_neighbor_empty(NeighborNode()) end
    else search(live,b,m,s,meta,f,set,adjacent(s,at,travel),travel) end

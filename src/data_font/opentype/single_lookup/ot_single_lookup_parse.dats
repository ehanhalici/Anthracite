#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_extension.sats"
staload "data_font/opentype/substitution/gsub_single_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_types.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup_work.sats"
staload "data_font/opentype/single_lookup/ot_single_lookup.sats"
fun cache{nb:nat}{g:nat}(b: !BufN(nb),h: OtSingleHeader,glyphs: int(g)): OtSingleLookupRead =
  case+ ot_single_tables_read_in(b,h,glyphs) of
  | ~SingleTablesRejected(e) => SingleLookupRejected(e)
  | ~SingleTablesAccepted(tables) => SingleLookupAccepted(OtSingleLookup(h,glyphs,tables))
fun checked{nb:nat}{g:nat}(b: !BufN(nb),h: OtSingleHeader,glyphs: int(g)): OtSingleLookupRead = case+ h.envelope of
  | SingleDirect() => cache(b,h,glyphs)
  | SingleExtended() => case+ ot_extension_lookup_validate_in(b,h.span,OtSubstitution(),h.count,h.floor) of
    | ~Some_vt(e) => SingleLookupRejected(e) | ~None_vt() => cache(b,h,glyphs)
implement ot_single_lookup_parse_in(b,s,glyphs) =
  if not(ot_glyph_domain_valid(glyphs)) then SingleLookupRejected(ot_error(OtGlyphDomain(),s)) else
  case+ nat_ix(glyphs) of
  | ~None_vt() => let val ()=println!("event=single_lookup_parse status=rejected reason=negative_glyphs")
    in SingleLookupRejected(ot_error(OtGlyphDomain(),s)) end
  | ~Some_vt(g) => case+ ot_single_header_parse_in(b,s) of
    | ~SingleHeaderRejected(e) => SingleLookupRejected(e)
    | ~SingleHeaderAccepted(h) => checked(b,h,g)
implement ot_single_lookup_parse(b,s,glyphs) = let
  val () = buf_index_borrow(b)
  val r = ot_single_lookup_parse_in(b,s,glyphs)
  val () = buf_unindex_borrow(b)
in r end

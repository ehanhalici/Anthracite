#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
#include "foundation/nat_ix.hats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/position/gpos_value_types.sats"
staload "data_font/opentype/position/gpos_values.sats"
staload "data_font/opentype/tables/opentype_coverage.sats"
staload "data_font/opentype/position/gpos_value_cache.sats"
staload "data_font/opentype/position/gpos_value_cache_types.sats"
staload "data_font/opentype/position/gpos_single_types.sats"
staload "data_font/opentype/position/gpos_single.sats"
datatype SingleKind = KindUniform | KindIndexed
fun values{t,n:nat}(b: !Buf,s: OtSpan,c: OtCoverageInfoOf(t),f: OtValueFormat,at: int,cached: int(n),
  floor: int,encoding: GposSingleEncoding(t,n),glyphs: Nat): GposSingleRead =
  case+ ot_value_cache_read(b,s,at,cached,f,floor) of
  | ~ValueCacheRejected(e) => PositionSingleRejected(e)
  | ~ValueCacheAccepted(cache) => PositionSingleAccepted(GposSingle(@{coverage=c,encoding=encoding,glyphs=glyphs},cache))
fun coverage(b: !Buf,s: OtSpan,glyphs: Nat,f: OtValueFormat,at: int,count: int,
  encoding: SingleKind): GposSingleRead = let
  val floor=iadd(at,imul(count,f.size))
  val target=ot_optional_child(s,ot_u16(b,s,2),floor)
in if igt(floor,s.length) then PositionSingleRejected(ot_error(OtBounds(),s)) else case+ target.kind of
  | ChildMissing() => PositionSingleRejected(ot_error(OtBounds(),s))
  | ChildInvalid() => PositionSingleRejected(ot_error(OtBounds(),s))
  | ChildPresent() => case+ ot_coverage_parse(b,target.span,glyphs) of
    | ~CoverageRejected(e) => PositionSingleRejected(e) | ~CoverageAccepted(c) => (case+ nat_ix(count) of
      | ~None_vt() => let val ()=println!("event=gpos_single status=rejected reason=negative_count")
        in PositionSingleRejected(ot_error(OtBounds(),s)) end
      | ~Some_vt(k) => (case+ encoding of
        | KindUniform() => values(b,s,c,f,at,1,floor,PositionUniform(),glyphs)
        | KindIndexed() => if c.total = k then
            (if ieq(f.size,0) then values(b,s,c,f,at,1,floor,PositionUniform(),glyphs)
             else values(b,s,c,f,at,k,floor,PositionIndexed(),glyphs))
          else PositionSingleRejected(ot_error(OtCoverageIndex(),s)))) end
fun format_of(b: !Buf,s: OtSpan,glyphs: Nat,f: OtValueFormat): GposSingleRead =
  case+ ot_u16(b,s,0) of
  | 1 => coverage(b,s,glyphs,f,6,1,KindUniform())
  | 2 => if ilt(s.length,8) then PositionSingleRejected(ot_error(OtBounds(),s))
    else coverage(b,s,glyphs,f,8,ot_u16(b,s,6),KindIndexed())
  | _ => PositionSingleRejected(ot_error(OtFormat(),s))
implement gpos_single_parse(b,s,glyphs) =
  if not(ot_span_valid(b,s)) orelse ilt(s.length,6) then PositionSingleRejected(ot_error(OtBounds(),s))
  else if not(ot_glyph_domain_valid(glyphs)) then PositionSingleRejected(ot_error(OtGlyphDomain(),s))
  else case+ nat_ix(glyphs) of
    | ~None_vt() => let val ()=println!("event=gpos_single status=rejected reason=negative_glyphs")
      in PositionSingleRejected(ot_error(OtGlyphDomain(),s)) end
    | ~Some_vt(g) => case+ ot_value_format(ot_u16(b,s,4)) of
      | ~ValueFormatRejected() => PositionSingleRejected(ot_error(OtFormat(),s))
      | ~ValueFormatAccepted(f) => format_of(b,s,g,f)

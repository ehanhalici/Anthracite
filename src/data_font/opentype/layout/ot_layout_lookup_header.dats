#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/tables/opentype_lookup_flags.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/layout/ot_layout_lookups.sats"
staload "data_font/opentype/layout/ot_layout_lookup_header.sats"
implement ot_lookup_header_floor(h) = let val c=airlock_int(h.count) in
  if c >= 0 then (if h.flags.useMarkSet then 8+2*c else 6+2*c)
  else let val ()=println! ("event=ot_lookup_header status=rejected reason=negative_count") in ~1 end end
(* The lookup header proven inside the image: the subtable count and the mark-set index are
   proven reads once the offsets (and the mark-set field) fit the span. *)
fun flagged{kind:int}{n,o,l:nat | o + l <= n; 6 <= l}(b: !BufN(n),s: OtSpanAt(o,l),a: OtLookupKind(kind),f: OtLookupFlags): OtLookupHeaderRead(kind) = let
  val count=ot_u16n(b,s,4)
in if f.useMarkSet then
    (if 8 + 2*count > s.length then LookupHeaderRejected(ot_error(OtBounds(),s))
     else LookupHeaderAccepted(@{span=s,action=a,flags=f,count=count,markSet=ot_u16n(b,s,6+2*count)}))
  else if 6 + 2*count > s.length then LookupHeaderRejected(ot_error(OtBounds(),s))
  else LookupHeaderAccepted(@{span=s,action=a,flags=f,count=count,markSet=0}) end
fun action{kind:int}{n,o,l:nat | o + l <= n; 6 <= l}(b: !BufN(n),s: OtSpanAt(o,l),a: OtLookupKind(kind)): OtLookupHeaderRead(kind) =
  case+ ot_lookup_flags_of(ot_u16n(b,s,2)) of
  | ~FlagsRejected(reason) => LookupHeaderRejected(ot_error(reason,s))
  | ~FlagsAccepted(f) => flagged(b,s,a,f)
implement ot_lookup_header_parse_n(b,s,domain) =
  if s.length < 6 then LookupHeaderRejected(ot_error(OtBounds(),s))
  else case+ ot_lookup_kind_of(domain,ot_u16n(b,s,0)) of
  | ~None_vt() => LookupHeaderRejected(ot_error(OtUnsupported(),s))
  | ~Some_vt(a) => action(b,s,a)
fun parse_bound{kind:int}{n:nat}(b: !BufN(n),s0: OtSpan,domain: OtLayoutDomain(kind)): OtLookupHeaderRead(kind) = let
  val s=ot_span_lift(s0)
in if ot_span_in(bufn_len(b),s) then ot_lookup_header_parse_n(b,s,domain)
  else LookupHeaderRejected(ot_error(OtBounds(),s0)) end
implement ot_lookup_header_parse(b,s,domain) = let
  val () = buf_index_borrow(b)
  val r = parse_bound(b,s,domain)
  val () = buf_unindex_borrow(b)
in r end

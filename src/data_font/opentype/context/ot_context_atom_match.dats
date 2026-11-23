#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/context/ot_context_types.sats"
staload "data_font/opentype/layout/ot_layout_types.sats"
staload "data_font/opentype/tables/opentype_classdef.sats"
staload "data_font/opentype/context/ot_context_match_work.sats"
fun value(b: !Buf,glyph: int,c: OtClassInfo,atom: OtContextAtom): int = case+ atom of
  | LiteralGlyph() => glyph | LiteralClass() => ot_classdef_value(b,c,glyph)
(* Reads input[s+i], i < n, inside the c bytes: 4*(s+i+n) <= c. *)
fun forward {n,i,s,c:nat | 4*(s+i+n) <= c} .<n>. (n: int(n),b: !Buf,p: OtContextPattern,at: int,input: !BufN(c),
  start: int(s),c: OtClassInfo,atom: OtContextAtom,i: int(i)): bool =
  if n = 0 then true else let
    val expected=ot_u16(b,p.span,iadd(at,imul(i,2)))
    val actual=value(b,bufn_get32(input,start+i),c,atom)
  in if ine(expected,actual) then false else forward(n-1,b,p,at,input,start,c,atom,i+1) end
(* Reads input[s-1-i], i < n, with i+n <= s and 4*s <= c. *)
fun backtrack {n,i,s,c:nat | i+n <= s; 4*s <= c} .<n>. (n: int(n),b: !Buf,p: OtContextPattern,input: !BufN(c),
  start: int(s),c: OtClassInfo,atom: OtContextAtom,i: int(i)): bool =
  if n = 0 then true else let
    val expected=ot_u16(b,p.span,iadd(p.backAt,imul(i,2)))
    val actual=value(b,bufn_get32(input,start-1-i),c,atom)
  in if ine(expected,actual) then false else backtrack(n-1,b,p,input,start,c,atom,i+1) end
fun matched {c,s,back,inp,look:nat | 4*(s+inp+look) <= c; back <= s; 1 <= inp}(b: !Buf,info: OtContextInfo,p: OtContextPattern,
  input: !BufN(c),start: int(s),back: int(back),inp: int(inp),look: int(look),atom: OtContextAtom): bool =
  backtrack(back,b,p,input,start,info.backClass,atom,0) andalso
  forward(inp-1,b,p,p.inputAt,input,start+1,info.inputClass,atom,0) andalso
  forward(look,b,p,p.lookAt,input,start+inp,info.lookClass,atom,0)
implement ot_context_atoms_match(b,info,p,input,count,start,inputLimit,atom) = let
  val back=airlock_int(p.backCount) and inp=airlock_int(p.inputCount) and look=airlock_int(p.lookCount)
in if ile(p.inputCount,inputLimit) then
    (if back >= 0 then (if look >= 0 then (if inp >= 1 then (if back <= start then (if inp <= count-start then
      (if look <= count-start-inp then matched(b,info,p,input,start,back,inp,look,atom) else false) else false) else false) else false) else false) else false)
  else false end

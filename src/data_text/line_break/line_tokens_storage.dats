#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_tokens.sats"
#include "data_text/unicode/buf_view.hats"

implement line_missing() = @{kind=LMissing(),cp= ~1,
  facts= @{east=false,initial=false,final=false,potential=false},zwj=false,source= ~1}

implement line_tokens_make(capacity) = let
  val n = airlock_below(capacity,MAX_REC_FUEL)
  val bytes = imul(n,4)
in LineTokens(buf_make(bytes),buf_make(bytes),buf_make(bytes),
    buf_make(bytes),buf_make(n),0) end

fun flag(b: bool): int = if b then 1 else 0

implement line_tokens_put(tokens,index,t) = case+ tokens of
  | @LineTokens(kinds,points,facts,starts,joins,n) => let
      val at = imul(index,4)
      val () = field_set32(kinds,index,line_class_code(t.kind))
      val () = field_set32(points,index,t.cp)
      val () = field_set32(starts,index,t.source)
      val () = field_set(joins,index,flag(t.zwj))
      val () = field_set(facts,at,flag(t.facts.east))
      val () = field_set(facts,iadd(at,1),flag(t.facts.initial))
      val () = field_set(facts,iadd(at,2),flag(t.facts.final))
      val () = field_set(facts,iadd(at,3),flag(t.facts.potential))
    in fold@(tokens) end

implement line_tokens_mark(tokens,index,zwj) = case+ tokens of
  | @LineTokens(kinds,points,facts,starts,joins,n) => let
      val () = field_set(joins,index,flag(zwj)) in fold@(tokens) end

fun token_at(tokens: !LineTokens,index: int): LineToken = case+ tokens of
  | @LineTokens(kinds,points,facts,starts,joins,n) => let
      val at = imul(index,4)
      val r: LineToken = @{kind=line_class_of(field_get32(kinds,index)),cp=field_get32(points,index),
        facts= @{east=ine(field_get(facts,at),0),initial=ine(field_get(facts,iadd(at,1)),0),
          final=ine(field_get(facts,iadd(at,2)),0),potential=ine(field_get(facts,iadd(at,3)),0)},
        zwj=ine(field_get(joins,index),0),source=field_get32(starts,index)}
      prval () = fold@(tokens)
    in r end

implement line_tokens_get(tokens,index) =
  if ilt(index,0) orelse ige(index,line_tokens_count(tokens)) then line_missing() else token_at(tokens,index)

implement line_tokens_count(tokens) = let val+ LineTokens(a,b,c,d,e,n) = tokens in n end
implement line_tokens_finish(tokens,count) = let val+ ~LineTokens(a,b,c,d,e,n) = tokens in
  LineTokens(a,b,c,d,e,count) end
implement line_tokens_dispose(tokens) = let val+ ~LineTokens(a,b,c,d,e,n) = tokens in
  buf_free(a); buf_free(b); buf_free(c); buf_free(d); buf_free(e) end

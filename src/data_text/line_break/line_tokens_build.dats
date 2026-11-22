#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/line_break/line_types.sats"
staload "data_text/line_break/line_source.sats"
staload "data_text/line_break/line_tokens.sats"
staload "data_text/line_break/line_groups.sats"
staload "data_text/utf8/utf8.sats"
staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"

typedef BuildState = @{count=int,previous=LineClass}

fun normalized_token(t: LineToken): LineToken =
  if line_is_combining(t.kind) then line_unbound_mark(t) else t

fun append(tokens: !LineTokens,t: LineToken,state: BuildState): BuildState = let
  val token = normalized_token(t)
  val () = line_tokens_put(tokens,state.count,token)
in @{count=iadd(state.count,1),previous=token.kind} end

fun consume(tokens: !LineTokens,t: LineToken,state: BuildState): BuildState =
  if line_is_combining(t.kind) andalso line_accepts_marks(state.previous) then let
    val () = line_tokens_mark(tokens,isub(state.count,1),t.zwj)
  in state end else append(tokens,t,state)

fun build {n,i:nat | i <= n} .<n-i>. (map: !PropertyMap(4),
  width: !PropertyMap(5),category: !PropertyMap(6),emoji: !UnicodeDb,
  text: !ScalarText,tokens: !LineTokens,i: int(i),n: int(n),state: BuildState): int =
  if i >= n then state.count else let
    val token = line_source_token(map,width,category,emoji,scalar_value(text,i),i)
    val next = consume(tokens,token,state)
  in build(map,width,category,emoji,text,tokens,i+1,n,next) end

implement line_tokens_build(map,width,category,emoji,text) = let
  val n = airlock_nat(scalar_count(text))
  val tokens = line_tokens_make(n)
  val count = build(map,width,category,emoji,text,tokens,0,n,
    @{count=0,previous=LMissing()})
in line_tokens_finish(tokens,count) end

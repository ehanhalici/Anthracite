#include "font/glyph/core/glyph_reverse_test.hats"
#include "support/test_errors.hats"
fun rows{n:nat} .<n>. (left: int(n),run: !GlyphRun(1),node: int,acc: int): int =
  if left = 0 then acc else let val row=glyph_run_query(run,node)
    val error=if ieq(row.core.glyph,11) andalso ieq(row.core.sourceStart,node)
      andalso ieq(row.core.sourceEnd,iadd(node,1)) andalso ieq(row.core.cluster,node) then 0 else 1
  in rows(left-1,run,iadd(node,1),iadd(acc,error)) end
implement reverse_pass_stress() = test_errors_nat(let
  val mb=ligation_test_metadata_bytes() val m=ligation_test_metadata(mb)
  val b=reverse_pass_table() val t=reverse_pass_parse(b) var errors: int=0
  val+ ~GlyphPassResult(r,status,visited,matches)=glyph_pass_reverse(b,t,m,reverse_pass_run(WORD16_SIGN_BIT,errors),
    @{kind=GlyphAll(),mask=0u})
  val ok=reverse_pass_ready(status) andalso ieq(visited,WORD16_SIGN_BIT) andalso ieq(matches,32767)
  val total=iadd(errors+rows(WORD16_SIGN_BIT,r,0,0),if ok then 0 else 1)
  val ()=glyph_run_dispose(r) and ()=ot_reverse_lookup_dispose(t) and ()=buf_free(b)
  val ()=glyph_metadata_dispose(m) and ()=buf_free(mb)
in total end)

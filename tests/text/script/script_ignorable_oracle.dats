#include "text/script/script_test.hats"
fun assign{n,cp:nat} .<n>. (left: int(n),dense: !BufN(1114112),cp: int(cp)): void =
  if left = 0 then () else if cp < bufn_capacity(dense) then let val ()=bufn_set(dense,cp,1) in assign(left-1,dense,cp+1) end else ()
fun row(b: !Buf,dense: !BufN(1114112),p: int,en: int): void =
  if ige(p,en) orelse text_token_is(b,p,iadd(p,1),"#") then () else let val r=script_source_range(b,p,en)
  in if text_token_is(b,r.field,en,"Default_Ignorable_Code_Point")
    then assign(airlock_nat(iadd(isub(r.last,r.first),1)),dense,airlock_nat(r.first)) else () end
fun lines{n:nat} .<n>. (left: int(n),b: !Buf,dense: !BufN(1114112),p: int,en: int): void =
  if ige(p,en) then () else if left = 0 then () else let val finish=text_line_end(b,p,en)
    val ()=row(b,dense,text_skip_space(b,p,finish),finish)
  in lines(left-1,b,dense,iadd(finish,1),en) end
fun compare{n,cp:nat | n+cp <= 1114112} .<n>. (left: int(n),d: !PropertyMap(8),dense: !BufN(1114112),cp: int(cp),errors: int): int =
  if left = 0 then errors else let val ok=ieq(property_value(d,cp),bufn_get(dense,cp))
  in compare(left-1,d,dense,cp+1,iadd(errors,if ok then 0 else 1)) end
implement script_test_ignorables(d,path) = case+ text_file_read(path) of | ~TextFileError(code) => 1
  | ~TextFile(b) => let val dense=bufn_make(1114112)
    val ()=lines(airlock_nat(buf_len(b)),b,dense,0,buf_len(b))
    val errors=compare(1114112,d,dense,0,0) val ()=buf_free(b) and ()=bufn_free(dense)
  in errors end

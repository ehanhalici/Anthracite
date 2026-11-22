#include "script_compile_internal.hats"
fun range_of_slice(s: &Buf >> Buf,p: int): ScriptSourceRange = let
  val () = buf_index_var(s)
  val e = bufn_len(s)
  val row = source_range(s,e,0)
  val () = buf_unindex_var(s)
in @{first=row.first,last=row.last,field=iadd(p,row.field),valid=row.valid} end
implement script_source_range(b,p,en) = let var s: Buf = slice_copy(b,p,en)
  val r = range_of_slice(s,p) val () = buf_free(s)
in r end
fun tag_of_slice(s: &Buf >> Buf): int = let
  val () = buf_index_var(s)
  val e = bufn_len(s)
  val code = source_tag(s,e,0)
  val () = buf_unindex_var(s)
in code end
implement script_source_tag(b,p,en) =
  if ilt(p,0) orelse igt(p,isub(en,4)) then ~1 else let var s: Buf = slice_copy(b,p,en)
    val code = tag_of_slice(s) val () = buf_free(s)
  in code end

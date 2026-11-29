#include "script_compile_internal.hats"

fun range_of_slice(s: &Buf >> Buf, p: int): ScriptSourceRange = let
    val () = buf_index_var(s)
    val e = bufn_len(s)
    val row = source_range(s, e, 0)
    val () = buf_unindex_var(s)
in
    @{first = row.first, last = row.last, field = iadd(p, row.field), valid = row.valid}
end

implement script_source_range(b, p, en) = let
    var s: Buf = slice_copy(b, p, en)
    val r = range_of_slice(s, p)
    val () = buf_free(s)
in
    r
end

fun tag_of_slice(s: &Buf >> Buf): int = let
    val () = buf_index_var(s)
    val e = bufn_len(s)
    val code = source_tag(s, e, 0)
    val () = buf_unindex_var(s)
in
    code
end

fun source_tag_raw(b: !Buf, p: int, en: int): int =
    if ilt(p, 0) orelse igt(p, isub(en, 4)) then
        ~1
    else let
        var s: Buf = slice_copy(b, p, en)
        val code = tag_of_slice(s)
        val () = buf_free(s)
    in
        code
    end

(* The scanners return a tag code or ~1; anything below ~1 is logged and reported as no tag. *)
implement script_source_tag(b, p, en) = let
    val [t:int] tag = airlock_int(source_tag_raw(b, p, en))
in
    if tag >= ~1 then
        tag
    else let
        val () =
            println!("event=script_source_tag status=rejected reason=below_sentinel value=", tag)
    in
        ~1
    end
end

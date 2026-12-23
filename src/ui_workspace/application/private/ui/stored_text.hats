(* The shell's side of a range kept apart from its text (RangeCopy of ui_common.sats): the words of a
   table, or offsets found in the text. One its text does not hold is told here, and takes nothing. *)

fun stored_range_told(what: string): void =
    println!("event=stored_range status=rejected reason=outside_text what=", what)

(* The len bytes at off of text after the bytes of dst; what names them in the log. *)
fun append_stored{o,l:int}(
    dst: &Buf >> _,
    text: !Buf,
    off: int(o),
    len: int(l),
    what: string
): void =
    case+ buffer_append_sized(dst, text, off, len) of
    | RangeCopied() => ()
    | RangeOutside() => stored_range_told(what)

(* seg becomes the bytes [st, en) of text. *)
fun text_slice{s,e:nat | s <= e}(text: !Buf, st: int(s), en: int(e), seg: &Buf >> _): void = let
    val () = buffer_clear(seg)
in
    append_stored(seg, text, st, arith_sub(en, st), "text_slice")
end

(* dst becomes the path of a row of the file tree: empty when the tree has no such row. *)
fun tree_path_of(tree: !Buf, meta: &Buf >> _, row: MetaRow, dst: &Buf >> _): void =
    case+ row_path(tree, meta, row, dst) of
    | RowPathRead() => ()
    | RowPathNone() => ()
    | RowPathBroken() => stored_range_told("tree_path")

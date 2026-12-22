staload "data_ast/document/doc.sats"

(* A widget (image or embed) occupying [ns, ne) of the line [st, en) is inline when the line holds
   non-whitespace source outside the widget once the leading blockquote marks, indentation, list
   markers (-, *, + or 1. / 1)) and task boxes ([ ], [x]) are stripped: such a widget is stamped
   below the text rows of its line and the line step counts those rows. A line whose bounds lie
   outside the text holds nothing to read there: the bytes of [st, en) the text has are read, an
   empty or inverted range has no text. *)
fun embed_is_inline{n,t:nat}(
    d: !DocOf(n, t),
    st: DocPos,
    en: DocPos,
    ns: DocPos,
    ne: DocPos
):<!ntm> bool

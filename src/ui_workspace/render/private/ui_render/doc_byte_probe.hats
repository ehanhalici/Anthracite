(* The byte at p as a proposition: p lies inside the text and its byte is ch.
   An outside position holds no byte, so the answer is false (not a default);
   a caller that needs the byte itself parses with text_ix. *)
fun doc_byte_is{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, ch: int): bool =
  case+ text_ix(doc_text_len(d), p) of
  | ~Some_vt(q) => ieq(doc_byte_at(d, q), ch)
  | ~None_vt() => false

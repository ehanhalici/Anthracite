#ifndef ANTHRACITE_TEST_LINE_IX_HATS
#define ANTHRACITE_TEST_LINE_IX_HATS

staload "airlock.sats"
staload "data_ast/document/doc.sats"

(* A plain test number read as a line: the line itself when the table has it, else the line count,
   whose geometry reads 0. *)
fun doc_line_ix{n,t:nat}(d: !DocOf(n, t), line: int): DocLineCount = let
    val lines = doc_nlines(d)
in
    case+ node_ix(lines, airlock_int(line)) of
    | @{found = true, at = l} => l
    | @{found = false, at = _} => lines
end

#endif

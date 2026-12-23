staload "data_ast/document/doc.sats"

(* Whether a line table holds n lines: the one place that compares a count with DOC_LINE_MAX (a word
   for each of them fits a buffer). A template: a user writes
     staload "data_ast/document/line_limit.sats"
     staload _ = "data_ast/document/line_limit.dats" *)
fun{} line_count_fits{n:nat}(n: int(n)):<> bool(n <= DOC_LINE_MAX)

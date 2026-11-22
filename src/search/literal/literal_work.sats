staload "mem.sats"
(* A validated case-fold table: header, count e and 2 words per entry fit the
   capacity t (checked once at load, by literal_case_open). *)
datavtype LiteralTable = {t,e:nat | 4*(3+2*e) <= t} LiteralTable of (BufN(t), int(e))
(* Consumes the bytes; None_vt when the data is corrupt (they are released). *)
fun literal_case_open(table: Buf): Option_vt(LiteralTable)
fun literal_case_lookup{t,e:nat | 4*(3+2*e) <= t}(table: !BufN(t),count: int(e),scalar: int): int
fun literal_fold{t,e:nat | 4*(3+2*e) <= t}(table: !BufN(t),count: int(e),source: !Buf,text: &Buf >> _,starts: &Buf >> _,ends: &Buf >> _): void

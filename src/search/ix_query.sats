#define ATS_DYNLOADFLAG 0

staload "mem.sats"

datatype QOp =
    | QPlain of ()
    | QTag of ()
    | QWiki of ()
    | QHeading of ()
    | QFile of ()
    | QTask of ()
    | QCode of ()

(* The stored word of an operator: 0 plain .. 6 code. *)
fun qop_code(qop: QOp): [c:nat | c <= 6] int(c)
fun qop_of(code: int): QOp

macdef MAX_QUERY_TERMS = 8

(* The number of terms parsed: 0..8 (MAX_QUERY_TERMS). *)
fun ix_query_parse(q: !Buf, pool: &Buf >> _, terms: &Buf >> _): [n:nat | n <= 8] int(n)

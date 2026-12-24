(* The words of a keyboard map's text. The text comes from outside the program: every function below reads
   any bytes, stays inside the span it is given, and goes forward by a byte at least, so a loop over the
   words of a text ends. *)
staload "mem.sats"
staload "foundation/arith.sats"

datatype TokenKind =
    (* the span holds no more words *)
    | TokenEnd
    (* a name or a number *)
    | TokenWord
    (* the name of a key: <AE01> *)
    | TokenKey
    (* "..." *)
    | TokenText
    (* any other byte *)
    | TokenMark
    (* a key's name or a text that is not closed *)
    | TokenBroken

(* The first word of [i, e): the bytes of it without its delimiters are the size at at, and the next one is
   looked for from next on. mark is the byte of a TokenMark, 0 else. *)
typedef Token(i:int,e:int) = [a,l,x:nat | i <= a; a + l <= x; x <= e; i < x || i == e] @{
    kind = TokenKind,
    mark = ByteValue,
    at = int(a),
    size = int(l),
    next = int(x)
}

fun token{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e)
):<> Token(i, e)

(* Where the span [i, e) has the mark stop outside every bracket opened in it: at the mark, and after
   it; the end of the span when it has none. *)
typedef Stop(i:int,e:int) = [z,x:nat | i <= z; z <= x; x <= e; i < x || i == e] @{
    at = int(z),
    next = int(x)
}

fun mark_after{m,e:nat | e <= m; m <= SZ_MAX}{i:nat | i <= e}(
    text: !BufN(m),
    i: int(i),
    e: int(e),
    stop: ByteValue
):<> Stop(i, e)

(* Whether the word is name, which is written in lower case, whatever the case of the word is. *)
fun word_is{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}{k:nat}(
    text: !BufN(m),
    at: int(a),
    size: int(l),
    name: string(k)
):<> bool

(* Whether two words are the same bytes. *)
fun words_same{m:nat | m <= SZ_MAX}{a,l,b,k:nat | a + l <= m; b + k <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l),
    at2: int(b),
    size2: int(k)
):<> bool

(* The number a word is, in tens or, after 0x, in sixteens; ~1 when it is none or an int does not hold it. *)
typedef NumberRead = [v:int | v >= ~1] int(v)

fun word_number{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> NumberRead
(* The same for a word that is all digits of sixteens. *)
fun hex_number{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> NumberRead

(* Whether the word is a yes: true, yes, on or 1. *)
fun word_is_yes{m:nat | m <= SZ_MAX}{a,l:nat | a + l <= m}(
    text: !BufN(m),
    at: int(a),
    size: int(l)
):<> bool

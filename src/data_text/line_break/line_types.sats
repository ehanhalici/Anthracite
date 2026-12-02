staload "mem.sats"
staload "foundation/arith.sats"

(* Nullary Unicode roles: no per-scalar allocation. Codes exist only in
   binary property/storage adapters. LMissing is context, never a scalar. *)
datatype LineClass =
    | LXX
    | LAI
    | LAK
    | LAL
    | LAP
    | LAS
    | LB2
    | LBA
    | LBB
    | LBK
    | LCB
    | LCJ
    | LCL
    | LCM
    | LCP
    | LCR
    | LEB
    | LEM
    | LEX
    | LH2
    | LH3
    | LHH
    | LHL
    | LHY
    | LID
    | LIN
    | LIS
    | LJL
    | LJT
    | LJV
    | LLF
    | LNL
    | LNS
    | LNU
    | LOP
    | LPO
    | LPR
    | LQU
    | LRI
    | LSA
    | LSG
    | LSP
    | LSY
    | LVF
    | LVI
    | LWJ
    | LZW
    | LZWJ

    | LGL
    | LMissing

datatype LineDecision =
      LinePending
    | LineForbidden
    | LineOptional
    | LineMandatory

datatype LineBreak =
      BreakForbidden
    | BreakOptional
    | BreakMandatory

typedef LineFacts = @{
    east = bool,
    initial = bool,
    final = bool,
    potential = bool
}

(* The source scalar of a token is kept beside it in the token columns (line_tokens_source), where
   its range is a type. *)
typedef LineToken = @{
    kind = LineClass,
    cp = int,
    facts = LineFacts,
    zwj = bool
}

(* The token position of the last non-space token, ~1 before the first. *)
typedef LineAnchor = [a:int | ~1 <= a; a < SZ_MAX] int(a)

(* regional is the parity of the run of regional indicators that ends at the token (LB30a only
   asks whether the run is odd). *)
typedef LineState = @{
    anchor = LineAnchor,
    numeric = bool,
    beforeNumeric = bool,
    regional = natLt(2)
}

typedef LineContext = @{
    left = LineToken,
    right = LineToken,
    before = LineToken,
    next = LineToken,
    next2 = LineToken,
    anchor = LineToken,
    beforeAnchor = LineToken,
    state = LineState
}

(* cap tokens (a word column is a size, so 4*cap <= SZ_MAX): the three word columns hold 4*cap
   bytes and the join flags cap bytes, checked once when the tokens are made; the sources are the
   scalar positions of the tokens, at most cap by their element type; count (<= cap) is the number
   of tokens written. Every put and mark below cap is proven. *)
datavtype LineTokensOf(cap:int) =
    {a,b,c,e:nat |
        4 * cap <= SZ_MAX;
        4 * cap <= a;
        4 * cap <= b;
        4 * cap <= c;
        cap <= e
    }{l:addr}{n:nat | n <= cap} LineTokensOf(cap) of (
        BufN(a),
        BufN(b),
        BufN(c),
        arrayptr(natLte(cap), l, cap),
        BufN(e),
        int(cap),
        int(n)
    )

vtypedef LineTokens = [cap:nat] LineTokensOf(cap)

(* n scalars have n+1 boundary slots (index n is the end of text): the byte
   column is allocated for them once, so a checked slot is a proven offset. *)
datavtype LineBreakMapOf(n:int) =
    {c:nat | n + 1 <= c} LineBreakMap(n) of (BufN(c), int(n))

vtypedef LineBreakMap = [n:nat] LineBreakMapOf(n)

fun line_class_of(code: int):<> LineClass
(* The stored code of a class: 0..48, or ~1 for LMissing (context, never a scalar). *)
fun line_class_code(kind: LineClass):<> [c:int | c >= ~1; c <= 48] int(c)
fun line_break_code(boundary: LineBreak):<> [c:nat | c <= 2] int(c)
fun line_finalize(decision: LineDecision):<> LineBreak

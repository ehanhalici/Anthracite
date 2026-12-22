fn math_sym_greek_lo1(cmd: string):<1> string =
    if cstr_same(cmd, "alpha") then
        "α"
    else if cstr_same(cmd, "beta") then
        "β"
    else if cstr_same(cmd, "gamma") then
        "γ"
    else if cstr_same(cmd, "delta") then
        "δ"
    else if cstr_same(cmd, "epsilon") then
        "ε"
    else if cstr_same(cmd, "zeta") then
        "ζ"
    else if cstr_same(cmd, "eta") then
        "η"
    else if cstr_same(cmd, "theta") then
        "θ"
    else if cstr_same(cmd, "iota") then
        "ι"
    else if cstr_same(cmd, "kappa") then
        "κ"
    else if cstr_same(cmd, "lambda") then
        "λ"
    else if cstr_same(cmd, "mu") then
        "μ"
    else
        ""

fn math_sym_greek_lo2(cmd: string):<1> string =
    if cstr_same(cmd, "nu") then
        "ν"
    else if cstr_same(cmd, "xi") then
        "ξ"
    else if cstr_same(cmd, "pi") then
        "π"
    else if cstr_same(cmd, "rho") then
        "ρ"
    else if cstr_same(cmd, "sigma") then
        "σ"
    else if cstr_same(cmd, "tau") then
        "τ"
    else if cstr_same(cmd, "upsilon") then
        "υ"
    else if cstr_same(cmd, "phi") then
        "φ"
    else if cstr_same(cmd, "chi") then
        "χ"
    else if cstr_same(cmd, "psi") then
        "ψ"
    else if cstr_same(cmd, "omega") then
        "ω"
    else
        ""

fn math_sym_greek_up(cmd: string):<1> string =
    if cstr_same(cmd, "Gamma") then
        "Γ"
    else if cstr_same(cmd, "Delta") then
        "Δ"
    else if cstr_same(cmd, "Theta") then
        "Θ"
    else if cstr_same(cmd, "Lambda") then
        "Λ"
    else if cstr_same(cmd, "Xi") then
        "Ξ"
    else if cstr_same(cmd, "Pi") then
        "Π"
    else if cstr_same(cmd, "Sigma") then
        "Σ"
    else if cstr_same(cmd, "Phi") then
        "Φ"
    else if cstr_same(cmd, "Psi") then
        "Ψ"
    else if cstr_same(cmd, "Omega") then
        "Ω"
    else
        ""

fn math_sym_ops(cmd: string):<1> string =
    if cstr_same(cmd, "sum") then
        "∑"
    else if cstr_same(cmd, "prod") then
        "∏"
    else if cstr_same(cmd, "int") then
        "∫"
    else if cstr_same(cmd, "sqrt") then
        "√"
    else if cstr_same(cmd, "infty") then
        "∞"
    else if cstr_same(cmd, "pm") then
        "±"
    else if cstr_same(cmd, "mp") then
        "∓"
    else if cstr_same(cmd, "times") then
        "×"
    else if cstr_same(cmd, "div") then
        "÷"
    else if cstr_same(cmd, "cdot") then
        "·"
    else if cstr_same(cmd, "approx") then
        "≈"
    else if cstr_same(cmd, "neq") orelse cstr_same(cmd, "ne") then
        "≠"
    else if cstr_same(cmd, "leq") orelse cstr_same(cmd, "le") then
        "≤"
    else if cstr_same(cmd, "geq") orelse cstr_same(cmd, "ge") then
        "≥"
    else if cstr_same(cmd, "over") then
        " / "
    else if cstr_same(cmd, "bar") then
        "¯"
    else
        ""

fn math_sym_rel(cmd: string):<1> string =
    if cstr_same(cmd, "to") orelse cstr_same(cmd, "rightarrow") then
        "→"
    else if cstr_same(cmd, "leftarrow") then
        "←"
    else if cstr_same(cmd, "Rightarrow") then
        "⇒"
    else if cstr_same(cmd, "Leftarrow") then
        "⇐"
    else if cstr_same(cmd, "iff") orelse cstr_same(cmd, "Leftrightarrow") then
        "⇔"
    else if cstr_same(cmd, "in") then
        "∈"
    else if cstr_same(cmd, "notin") then
        "∉"
    else if cstr_same(cmd, "partial") then
        "∂"
    else if cstr_same(cmd, "nabla") then
        "∇"
    else if cstr_same(cmd, "forall") then
        "∀"
    else if cstr_same(cmd, "exists") then
        "∃"
    else if cstr_same(cmd, "quad") then
        "  "
    else if cstr_same(cmd, "qquad") then
        "    "
    else
        ""

fn math_cmd_lookup(cmd: string):<1> string = let
    val s1 = math_sym_greek_lo1(cmd)
in
    if not(cstr_is_empty(s1)) then
        s1
    else let
        val s2 = math_sym_greek_lo2(cmd)
    in
        if not(cstr_is_empty(s2)) then
            s2
        else let
            val s3 = math_sym_greek_up(cmd)
        in
            if not(cstr_is_empty(s3)) then
                s3
            else let
                val s4 = math_sym_ops(cmd)
            in
                if not(cstr_is_empty(s4)) then
                    s4
                else
                    math_sym_rel(cmd)
            end
        end
    end
end

fn math_char_to_sup(c: DocByte):<> string =
    case+ c of
    | 48 => "⁰"
    | 49 => "¹"
    | 50 => "²"
    | 51 => "³"
    | 52 => "⁴"
    | 53 => "⁵"
    | 54 => "⁶"
    | 55 => "⁷"
    | 56 => "⁸"
    | 57 => "⁹"
    | 43 => "⁺"
    | 45 => "⁻"
    | 61 => "⁼"
    | 40 => "⁽"
    | 41 => "⁾"
    | 110 => "ⁿ"
    | 105 => "ⁱ"
    | 120 => "ˣ"
    | _ => ""

fn math_char_to_sub(c: DocByte):<> string =
    case+ c of
    | 48 => "₀"
    | 49 => "₁"
    | 50 => "₂"
    | 51 => "₃"
    | 52 => "₄"
    | 53 => "₅"
    | 54 => "₆"
    | 55 => "₇"
    | 56 => "₈"
    | 57 => "₉"
    | 43 => "₊"
    | 45 => "₋"
    | 61 => "₌"
    | 105 => "ᵢ"
    | 106 => "ⱼ"
    | 107 => "ₖ"
    | 110 => "ₙ"
    | 109 => "ₘ"
    | _ => ""

(* The end of the letters from p: the first non-letter of [p, e), or e. *)
fun scan_alpha_end_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
):<1> [q:int | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
in
    if p >= e then
        p
    else if is_ascii_alpha(doc_byte_at(d, p)) then
        scan_alpha_end_m(d, p + 1, e)
    else
        p
end

fun math_skip_sp_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
):<1> [q:int | p <= q; q <= e] int(q) = let
    prval () = doc_bounds(d)
in
    if p >= e then
        p
    else if is_space_tab(doc_byte_at(d, p)) then
        math_skip_sp_m(d, p + 1, e)
    else
        p
end

(* The brace closing an open group of [p, e) at depth k, or e. Each open brace counted lies
   before p, so k <= p + 1 (the opening brace of the group is at p - 1 or before). *)
fun find_brace_close_m
    {nD1,tD1:nat}
    {p:nat}
    {e:int | p <= e; e <= tD1}
    {k:int | 1 <= k; k <= p + 1}
    .<e-p>.
(d: !DocOf(nD1, tD1), p: int(p), e: int(e), depth: int(k)):<!ntm> [r:int | p <= r; r <= e] int(r) =
    if p < e then let
        prval () = doc_bounds(d)
        val b = doc_byte_at(d, p)
    in
        if b = 123 then
            find_brace_close_m(d, p + 1, e, depth + 1)
        else if b = 125 then (
            if depth <= 1 then
                p
            else
                find_brace_close_m(d, p + 1, e, depth - 1)
        ) else
            find_brace_close_m(d, p + 1, e, depth)
    end else
        e

(* The group {...} opened at p - 1: its contents run from p to the close c, and the text after
   it starts at c + 1 (or at e when the group is not closed). *)
fn brace_after{e,c:int | c <= e; e <= SZ_MAX}(
    e: int(e),
    c: int(c)
):<> [n:int | c <= n; n <= e] int(n) = if c < e then c + 1 else c

(* Which script a converted scalar is written in. *)
datatype MathScript =
      ScriptSuper
    | ScriptSub

fn math_script_scalar{nD1,tD1:nat}{p:nat}{e:int | p < e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _,
    script: MathScript
):<1> [q:int | p < q; q <= e] int(q) = let
    val finish = doc_cp_end(d, p, en)
    prval () = doc_bounds(d)
    val byte = doc_byte_at(d, p)
    val symbol = (
        case+ script of
        | ScriptSuper() => math_char_to_sup(byte)
        | ScriptSub() => math_char_to_sub(byte)
    ): string
    val () =
        if not(cstr_is_empty(symbol)) then
            buffer_append_string(out, symbol)
        else let
            val () = buf_push(
                out,
                case+ script of
                | ScriptSuper() => CHAR_CARET
                | ScriptSub() => CHAR_UNDERSCORE
            )
        in
            doc_buf_push_range_m(d, p, finish, out)
        end
in
    finish
end

fun convert_sup_run_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    out: &Buf >> _
):<1> void =
    if p < e then let
        prval () = doc_bounds(d)
        val next = math_script_scalar(d, p, e, out, ScriptSuper())
    in
        convert_sup_run_m(d, next, e, out)
    end else
        ()

fn convert_sup{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1}(
    d: !DocOf(nD1, tD1),
    p: int(p),
    en: int(e),
    out: &Buf >> _
):<1> [q:int | p <= q; q <= e] int(q) =
    if p >= en then
        p
    else if doc_byte_at(d, p) = CHAR_LBRACE then let
        prval () = doc_bounds(d)
        val close = find_brace_close_m(d, p + 1, en, 1)
        val () = convert_sup_run_m(d, p + 1, close, out)
    in
        brace_after(en, close)
    end else
        math_script_scalar(d, p, en, out, ScriptSuper())

fun convert_sub_run_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    out: &Buf >> _
):<1> void =
    if p < e then let
        prval () = doc_bounds(d)
        val next = math_script_scalar(d, p, e, out, ScriptSub())
    in
        convert_sub_run_m(d, next, e, out)
    end else
        ()

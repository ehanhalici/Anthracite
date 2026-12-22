fn math_sym_greek_lo1(cmd: string):<1> string =
    if ieq(c_strcmp(cmd, "alpha"), 0) then
        "α"
    else if ieq(c_strcmp(cmd, "beta"), 0) then
        "β"
    else if ieq(c_strcmp(cmd, "gamma"), 0) then
        "γ"
    else if ieq(c_strcmp(cmd, "delta"), 0) then
        "δ"
    else if ieq(c_strcmp(cmd, "epsilon"), 0) then
        "ε"
    else if ieq(c_strcmp(cmd, "zeta"), 0) then
        "ζ"
    else if ieq(c_strcmp(cmd, "eta"), 0) then
        "η"
    else if ieq(c_strcmp(cmd, "theta"), 0) then
        "θ"
    else if ieq(c_strcmp(cmd, "iota"), 0) then
        "ι"
    else if ieq(c_strcmp(cmd, "kappa"), 0) then
        "κ"
    else if ieq(c_strcmp(cmd, "lambda"), 0) then
        "λ"
    else if ieq(c_strcmp(cmd, "mu"), 0) then
        "μ"
    else
        ""

fn math_sym_greek_lo2(cmd: string):<1> string =
    if ieq(c_strcmp(cmd, "nu"), 0) then
        "ν"
    else if ieq(c_strcmp(cmd, "xi"), 0) then
        "ξ"
    else if ieq(c_strcmp(cmd, "pi"), 0) then
        "π"
    else if ieq(c_strcmp(cmd, "rho"), 0) then
        "ρ"
    else if ieq(c_strcmp(cmd, "sigma"), 0) then
        "σ"
    else if ieq(c_strcmp(cmd, "tau"), 0) then
        "τ"
    else if ieq(c_strcmp(cmd, "upsilon"), 0) then
        "υ"
    else if ieq(c_strcmp(cmd, "phi"), 0) then
        "φ"
    else if ieq(c_strcmp(cmd, "chi"), 0) then
        "χ"
    else if ieq(c_strcmp(cmd, "psi"), 0) then
        "ψ"
    else if ieq(c_strcmp(cmd, "omega"), 0) then
        "ω"
    else
        ""

fn math_sym_greek_up(cmd: string):<1> string =
    if ieq(c_strcmp(cmd, "Gamma"), 0) then
        "Γ"
    else if ieq(c_strcmp(cmd, "Delta"), 0) then
        "Δ"
    else if ieq(c_strcmp(cmd, "Theta"), 0) then
        "Θ"
    else if ieq(c_strcmp(cmd, "Lambda"), 0) then
        "Λ"
    else if ieq(c_strcmp(cmd, "Xi"), 0) then
        "Ξ"
    else if ieq(c_strcmp(cmd, "Pi"), 0) then
        "Π"
    else if ieq(c_strcmp(cmd, "Sigma"), 0) then
        "Σ"
    else if ieq(c_strcmp(cmd, "Phi"), 0) then
        "Φ"
    else if ieq(c_strcmp(cmd, "Psi"), 0) then
        "Ψ"
    else if ieq(c_strcmp(cmd, "Omega"), 0) then
        "Ω"
    else
        ""

fn math_sym_ops(cmd: string):<1> string =
    if ieq(c_strcmp(cmd, "sum"), 0) then
        "∑"
    else if ieq(c_strcmp(cmd, "prod"), 0) then
        "∏"
    else if ieq(c_strcmp(cmd, "int"), 0) then
        "∫"
    else if ieq(c_strcmp(cmd, "sqrt"), 0) then
        "√"
    else if ieq(c_strcmp(cmd, "infty"), 0) then
        "∞"
    else if ieq(c_strcmp(cmd, "pm"), 0) then
        "±"
    else if ieq(c_strcmp(cmd, "mp"), 0) then
        "∓"
    else if ieq(c_strcmp(cmd, "times"), 0) then
        "×"
    else if ieq(c_strcmp(cmd, "div"), 0) then
        "÷"
    else if ieq(c_strcmp(cmd, "cdot"), 0) then
        "·"
    else if ieq(c_strcmp(cmd, "approx"), 0) then
        "≈"
    else if ieq(c_strcmp(cmd, "neq"), 0) orelse ieq(c_strcmp(cmd, "ne"), 0) then
        "≠"
    else if ieq(c_strcmp(cmd, "leq"), 0) orelse ieq(c_strcmp(cmd, "le"), 0) then
        "≤"
    else if ieq(c_strcmp(cmd, "geq"), 0) orelse ieq(c_strcmp(cmd, "ge"), 0) then
        "≥"
    else if ieq(c_strcmp(cmd, "over"), 0) then
        " / "
    else if ieq(c_strcmp(cmd, "bar"), 0) then
        "¯"
    else
        ""

fn math_sym_rel(cmd: string):<1> string =
    if ieq(c_strcmp(cmd, "to"), 0) orelse ieq(c_strcmp(cmd, "rightarrow"), 0) then
        "→"
    else if ieq(c_strcmp(cmd, "leftarrow"), 0) then
        "←"
    else if ieq(c_strcmp(cmd, "Rightarrow"), 0) then
        "⇒"
    else if ieq(c_strcmp(cmd, "Leftarrow"), 0) then
        "⇐"
    else if ieq(c_strcmp(cmd, "iff"), 0) orelse ieq(c_strcmp(cmd, "Leftrightarrow"), 0) then
        "⇔"
    else if ieq(c_strcmp(cmd, "in"), 0) then
        "∈"
    else if ieq(c_strcmp(cmd, "notin"), 0) then
        "∉"
    else if ieq(c_strcmp(cmd, "partial"), 0) then
        "∂"
    else if ieq(c_strcmp(cmd, "nabla"), 0) then
        "∇"
    else if ieq(c_strcmp(cmd, "forall"), 0) then
        "∀"
    else if ieq(c_strcmp(cmd, "exists"), 0) then
        "∃"
    else if ieq(c_strcmp(cmd, "quad"), 0) then
        "  "
    else if ieq(c_strcmp(cmd, "qquad"), 0) then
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

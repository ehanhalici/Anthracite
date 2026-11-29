fun is_latex_alpha(b: int): bool =
    (ige(b, 65) andalso ile(b, 90)) orelse (ige(b, 97) andalso ile(b, 122))

fun is_math_space(b: int): bool = ieq(b, 32) orelse ieq(b, 9)

fun math_sym_greek_lo1(cmd: string): string =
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

fun math_sym_greek_lo2(cmd: string): string =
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

fun math_sym_greek_up(cmd: string): string =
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

fun math_sym_ops(cmd: string): string =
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

fun math_sym_rel(cmd: string): string =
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

fun math_cmd_lookup(cmd: string): string = let
    val s1 = math_sym_greek_lo1(cmd)
in
    if igt(c_strlen(s1), 0) then
        s1
    else let
        val s2 = math_sym_greek_lo2(cmd)
    in
        if igt(c_strlen(s2), 0) then
            s2
        else let
            val s3 = math_sym_greek_up(cmd)
        in
            if igt(c_strlen(s3), 0) then
                s3
            else let
                val s4 = math_sym_ops(cmd)
            in
                if igt(c_strlen(s4), 0) then
                    s4
                else
                    math_sym_rel(cmd)
            end
        end
    end
end

fun math_char_to_sup(c: int): string =
    if ieq(c, 48) then
        "⁰"
    else if ieq(c, 49) then
        "¹"
    else if ieq(c, 50) then
        "²"
    else if ieq(c, 51) then
        "³"
    else if ieq(c, 52) then
        "⁴"
    else if ieq(c, 53) then
        "⁵"
    else if ieq(c, 54) then
        "⁶"
    else if ieq(c, 55) then
        "⁷"
    else if ieq(c, 56) then
        "⁸"
    else if ieq(c, 57) then
        "⁹"
    else if ieq(c, 43) then
        "⁺"
    else if ieq(c, 45) then
        "⁻"
    else if ieq(c, 61) then
        "⁼"
    else if ieq(c, 40) then
        "⁽"
    else if ieq(c, 41) then
        "⁾"
    else if ieq(c, 110) then
        "ⁿ"
    else if ieq(c, 105) then
        "ⁱ"
    else if ieq(c, 120) then
        "ˣ"
    else
        ""

fun math_char_to_sub(c: int): string =
    if ieq(c, 48) then
        "₀"
    else if ieq(c, 49) then
        "₁"
    else if ieq(c, 50) then
        "₂"
    else if ieq(c, 51) then
        "₃"
    else if ieq(c, 52) then
        "₄"
    else if ieq(c, 53) then
        "₅"
    else if ieq(c, 54) then
        "₆"
    else if ieq(c, 55) then
        "₇"
    else if ieq(c, 56) then
        "₈"
    else if ieq(c, 57) then
        "₉"
    else if ieq(c, 43) then
        "₊"
    else if ieq(c, 45) then
        "₋"
    else if ieq(c, 61) then
        "₌"
    else if ieq(c, 105) then
        "ᵢ"
    else if ieq(c, 106) then
        "ⱼ"
    else if ieq(c, 107) then
        "ₖ"
    else if ieq(c, 110) then
        "ₙ"
    else if ieq(c, 109) then
        "ₘ"
    else
        ""

fun scan_alpha_end_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
): int =
    if p < e then (
        if is_latex_alpha(doc_byte_at(d, p)) then
            scan_alpha_end_m(d, p + 1, e)
        else
            p
    ) else
        p

fun scan_alpha_end{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
    val sp = airlock_int(p)
    val se = airlock_int(en)
    val tl = doc_text_len(d)
in
    if sp >= 0 then (
        if sp <= se then (
            if se <= tl then
                scan_alpha_end_m(d, sp, se)
            else
                p
        ) else
            p
    ) else
        p
end

fun math_skip_sp_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e)
): [q:int | p <= q; q <= e] int(q) =
    if p < e then (
        if is_math_space(doc_byte_at(d, p)) then
            math_skip_sp_m(d, p + 1, e)
        else
            p
    ) else
        p

fun math_skip_sp{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
    val sp = airlock_int(p)
    val se = airlock_int(en)
    val tl = doc_text_len(d)
in
    if sp >= 0 then (
        if sp <= se then
            (if se <= tl then math_skip_sp_m(d, sp, se) else p)
        else
            p
    ) else
        p
end

fun find_brace_close_m{nD1,tD1:nat}{p:nat}{e:int | p <= e; e <= tD1} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    depth: int
): int =
    if p < e then let
        val b = doc_byte_at(d, p)
    in
        if ieq(b, 123) then
            find_brace_close_m(d, p + 1, e, iadd(depth, 1))
        else if ieq(b, 125) then (
            if ile(depth, 1) then
                p
            else
                find_brace_close_m(d, p + 1, e, isub(depth, 1))
        ) else
            find_brace_close_m(d, p + 1, e, depth)
    end else
        e

fun find_brace_close{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int): int = let
    val sp = airlock_int(p)
    val se = airlock_int(en)
    val tl = doc_text_len(d)
in
    if sp >= 0 then (
        if sp <= se then (
            if se <= tl then
                find_brace_close_m(d, sp, se, 1)
            else
                en
        ) else
            en
    ) else
        en
end

fun math_script_scalar{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    p: int,
    en: int,
    out: &Buf >> _,
    superscript: bool
): int = let
    val finish = doc_advance_cps(d, p, en, 1)
in
    case+ text_ix(doc_text_len(d), p) of
    | @{found = false, at = _} => p
    | @{found = true, at = q} => let
            val byte = doc_byte_at(d, q)
            val symbol =
                if superscript then
                    math_char_to_sup(byte)
                else
                    math_char_to_sub(byte)
            val () =
                if igt(c_strlen(symbol), 0) then
                    buffer_append_string(out, symbol)
                else let
                    val () = buf_push(
                        out,
                        if superscript then
                            CHAR_CARET
                        else
                            CHAR_UNDERSCORE
                    )
                in
                    doc_buf_push_range(d, p, finish, out)
                end
        in
            finish
        end
end

fun convert_sup_run_m{nD1,tD1:nat}{p,e:int | p <= e} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    out: &Buf >> _
): void =
    if p < e then let
        val next = math_script_scalar(d, p, e, out, true)
    in
        convert_sup_run_m(d, cursor_next(p, e, next), e, out)
    end else
        ()

fun convert_sup_run{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, out: &Buf >> _): void = let
    val sp = airlock_int(p)
    val se = airlock_int(en)
in
    if sp <= se then
        convert_sup_run_m(d, sp, se, out)
    else
        ()
end

fun convert_sup{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, out: &Buf >> _): int =
    if ige(p, en) then
        p
    else if doc_byte_is(d, p, CHAR_LBRACE) then let
        val close = find_brace_close(d, iadd(p, 1), en)
        val () = convert_sup_run(d, iadd(p, 1), close, out)
    in
        if ilt(close, en) then iadd(close, 1) else close
    end else
        math_script_scalar(d, p, en, out, true)

fun convert_sub_run_m{nD1,tD1:nat}{p,e:int | p <= e} .<e-p>. (
    d: !DocOf(nD1, tD1),
    p: int(p),
    e: int(e),
    out: &Buf >> _
): void =
    if p < e then let
        val next = math_script_scalar(d, p, e, out, false)
    in
        convert_sub_run_m(d, cursor_next(p, e, next), e, out)
    end else
        ()

fun convert_sub_run{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, en: int, out: &Buf >> _): void = let
    val sp = airlock_int(p)
    val se = airlock_int(en)
in
    if sp <= se then
        convert_sub_run_m(d, sp, se, out)
    else
        ()
end

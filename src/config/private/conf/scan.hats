(* The scanners read an indexed view of the text (BufN): it holds m bytes inside
   its capacity n and every position below is a static index <= m, so each byte
   read is proven. A dynamic position is parsed once per call (nat_ix); a negative
   one is rejected with a log line, never clamped. *)
fun match_n{n,p,i,k:nat | p + k <= n; i <= k} .<k-i>. (
    b: !BufN(n),
    p: int(p),
    s: string,
    i: int(i),
    k: int(k)
): bool =
    if i < k then (
        if ieq(bufn_get(b, p + i), c_str_byte(s, i)) then
            match_n(b, p, s, i + 1, k)
        else
            false
    ) else
        true

(* Start positions p .. m-sl-1 are tried. *)
fun search_n{n,m,p,sl:nat | p <= m; m <= n} .<m-p>. (
    b: !BufN(n),
    m: int(m),
    p: int(p),
    sl: int(sl),
    s: string
): [r:int | r >= ~1] int(r) =
    if p + sl < m then (
        if match_n(b, p, s, 0, sl) then
            p
        else
            search_n(b, m, p + 1, sl, s)
    ) else
        ~1

(* The position of s at or after from_i, or ~1 when it is not there (also for a
   rejected, negative from_i or key length: logged). *)
fun find_substr{n:nat}(b: !BufN(n), s: string, from_i: int): [r:int | r >= ~1] int(r) = let
    val m = bufn_len(b)
in
    case+ nat_ix(c_strlen(s)) of
    | ~None_vt() => let
            val () = println!("event=conf_parse status=rejected reason=negative_key_length")
        in
            ~1
        end
    | ~Some_vt(sl) => (
            case+ nat_ix(from_i) of
            | ~None_vt() => let
                    val () = println!(
                        "event=conf_parse status=rejected reason=negative_start value=",
                        from_i
                    )
                in
                    ~1
                end
            | ~Some_vt(p) => if p <= m then search_n(b, m, p, sl, s) else ~1
        )
end

fun scan_char{n,e,i:nat | i <= e; e <= n} .<e-i>. (
    b: !BufN(n),
    e: int(e),
    i: int(i),
    ch: int
): [q:nat | i <= q; q <= e] int(q) =
    if i < e then (
        if ieq(bufn_get(b, i), ch) then
            i
        else
            scan_char(b, e, i + 1, ch)
    ) else
        i

(* The scan end never passes the text: every caller gives buf_len or a position found inside it. *)
fun skip_in{n,m:nat | m <= n}(b: !BufN(n), m: int(m), i: int, n_end: int, ch: int): int = let
    val [p:int] p = airlock_int(i)
    val [e:int] e = airlock_int(n_end)
in
    if p < 0 then let
        val () = println!("event=conf_parse status=rejected reason=negative_start value=", p)
    in
        m
    end else if e < 0 then
        p
    else if e <= m then
        (if p <= e then scan_char(b, e, p, ch) else p)
    else
        (if p <= m then scan_char(b, m, p, ch) else p)
end

fun skip_to_char{n:nat}(b: !BufN(n), i: int, n_end: int, ch: int): int =
    skip_in(b, bufn_len(b), i, n_end, ch)

fun space_char(c: int): bool = ieq(c, CHAR_SPACE) orelse ieq(c, CHAR_TAB) orelse ieq(c, CHAR_LF)

fun scan_space{n,e,i:nat | i <= e; e <= n} .<e-i>. (
    b: !BufN(n),
    e: int(e),
    i: int(i)
): [q:nat | i <= q; q <= e] int(q) =
    if i < e then (
        if space_char(bufn_get(b, i)) then
            scan_space(b, e, i + 1)
        else
            i
    ) else
        i

macdef CONF_INT_MAX_DIV10 = 214748364
macdef CONF_INT_MAX_LAST_DIGIT = 7

(* The digits from i on as a number; ~1 when the number does not fit an int
   (the caller rejects it: ConfOutOfRange). *)
fun scan_digits{n,e,i:nat | i <= e; e <= n} .<e-i>. (
    b: !BufN(n),
    e: int(e),
    i: int(i),
    acc: int
): int =
    if i < e then (let
        val c = bufn_get(b, i)
    in
        if ige(c, CHAR_ZERO) andalso ile(c, CHAR_NINE) then (
            if igt(acc, CONF_INT_MAX_DIV10)
                orelse (ieq(acc, CONF_INT_MAX_DIV10)
                    andalso igt(isub(c, CHAR_ZERO), CONF_INT_MAX_LAST_DIGIT))
            then
                ~1
            else
                scan_digits(b, e, i + 1, iadd(imul(acc, 10), isub(c, CHAR_ZERO)))
        ) else
            acc
    end) else
        acc

fun digit_at{n,m,i:nat | i <= m; m <= n}(b: !BufN(n), m: int(m), i: int(i)): bool =
    if i < m then (let
        val c = bufn_get(b, i)
    in
        ige(c, CHAR_ZERO) andalso ile(c, CHAR_NINE)
    end) else
        false

fun past_colon{m,c:nat | c <= m}(m: int(m), c: int(c)): [q:nat | q <= m] int(q) =
    if c < m then c + 1 else c

(* A number field: its value, absent, or why it cannot be read. *)
datavtype ConfInt =
      IntAt of (int)
    | IntBad of (ConfReason)

fun signed_at{n,m,s:nat | s <= m; m <= n}(b: !BufN(n), m: int(m), start: int(s)): ConfInt =
    if start < m then (let
        val neg = ieq(bufn_get(b, start), CHAR_MINUS)
        val first = (if neg then start + 1 else start): [f:nat | f <= m] int(f)
    in
        if not(digit_at(b, m, first)) then
            IntBad(ConfNotNumber())
        else let
            val v = scan_digits(b, m, first, 0)
        in
            if ilt(v, 0) then
                IntBad(ConfOutOfRange())
            else
                IntAt(if neg then isub(0, v) else v)
        end
    end) else
        IntBad(ConfAbsent())

(* The number after the colon that follows pos (the end of a key). *)
fun int_after{n,p:nat}(b: !BufN(n), p: int(p)): ConfInt = let
    val m = bufn_len(b)
in
    if p <= m then
        signed_at(b, m, scan_space(b, m, past_colon(m, scan_char(b, m, p, CHAR_COLON))))
    else
        IntBad(ConfAbsent())
end

(* The number of the first key in [from, before): before < 0 is the end of the text. *)
fun int_field_in{n,k:nat}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    from: int,
    before: int
): ConfInt = let
    val pos = find_substr(b, key, from)
in
    if pos < 0 then
        IntBad(ConfAbsent())
    else if ige(before, 0) andalso ige(pos, before) then
        IntBad(ConfAbsent())
    else
        int_after(b, pos + klen)
end

fun int_field{n,k:nat}(b: !BufN(n), key: string, klen: int(k)): ConfInt =
    int_field_in(b, key, klen, 0, ~1)

(* Appends one rejection at the end, so the log keeps the order of the file. *)
fun reject_push_in{n:nat} .<n>. (
    rj: &ConfRejects(n) >> ConfRejects(n + 1),
    kind: string,
    why: ConfReason,
    fallback: string
): void =
    case+ rj of
    | ~ConfRejectsNil() => rj := ConfRejectsCons(kind, why, fallback, ConfRejectsNil())
    | @ConfRejectsCons(k, w, f, rest) => let
            val () = reject_push_in(rest, kind, why, fallback)
            prval () = fold@(rj)
        in
            ()
        end

fun reject_push(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string
): void = reject_push_in(rj, kind, why, fallback)

fun rejects_free{n:nat} .<n>. (r: ConfRejects(n)): void =
    case+ r of
    | ~ConfRejectsNil() => ()
    | ~ConfRejectsCons(k, w, f, rest) => rejects_free(rest)

implement conf_rejects_free(r) = rejects_free(r)

fun push_range{n,i,j:nat | i <= j; j <= n} .<j-i>. (
    dst: &Buf >> Buf,
    src: !BufN(n),
    i: int(i),
    j: int(j)
): void =
    if i < j then let
        val () = buf_push(dst, bufn_get(src, i))
    in
        push_range(dst, src, i + 1, j)
    end else
        ()

fun string_from{n,m,s:nat | s <= m; m <= n}(
    b: !BufN(n),
    m: int(m),
    start: int(s),
    dst: &Buf >> Buf
): bool = let
    val stop = scan_char(b, m, start, CHAR_QUOTE)
in
    if stop >= m then
        false
    else let
        val () = buffer_clear(dst)
        val () = push_range(dst, b, start, stop)
    in
        true
    end
end

fun extract_str_after{n:nat}(b: !BufN(n), pos: int, dst: &Buf >> Buf): bool = let
    val m = bufn_len(b)
in
    case+ nat_ix(pos) of
    | ~None_vt() => let
            val () =
                println!("event=conf_parse status=rejected reason=negative_position value=", pos)
        in
            false
        end
    | ~Some_vt(p) =>
        if p <= m then let
            val i = scan_char(b, m, p, CHAR_QUOTE)
        in
            if i >= m then
                false
            else
                string_from(b, m, i + 1, dst)
        end else
            false
end

implement conf_active_vault(content, dst) = let
    val () = buffer_clear(dst)
    val pos = find_substr(content, KEY_ACTIVE_VAULT, 0)
in
    if ige(pos, 0) then
        extract_str_after(content, iadd(pos, KEY_ACTIVE_VAULT_LEN), dst)
    else
        false
end

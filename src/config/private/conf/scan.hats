(* The scanners read an indexed view of the text (BufN): it holds m bytes inside
   its capacity n and every position below is a static index <= m <= SZ_MAX, so each byte
   read and each sum of positions is proven. *)
fun match_n{n,m,p,i,k,l:nat | p + k <= m; m <= n; m <= SZ_MAX; i <= k; i <= l} .<k-i>. (
    b: !BufN(n),
    m: int(m),
    p: int(p),
    s: string(l),
    i: int(i),
    k: int(k)
):<1> bool =
    if i >= k then
        true
    else if string_is_atend_gint(s, i) then
        false
    else if bufn_get(b, p + i) = str_byte(s, i) then
        match_n(b, m, p, s, i + 1, k)
    else
        false

(* Start positions p .. m-sl-1 are tried. *)
fun search_n{n,m,p,sl,l:nat | p <= m; m <= n; m <= SZ_MAX; sl <= SZ_MAX} .<m-p>. (
    b: !BufN(n),
    m: int(m),
    p: int(p),
    sl: int(sl),
    s: string(l)
):<1> [r:int | ~1 <= r; r + sl <= SZ_MAX] int(r) =
    if p + sl < m then (
        if match_n(b, m, p, s, 0, sl) then
            p
        else
            search_n(b, m, p + 1, sl, s)
    ) else
        ~1

(* The position of s (klen bytes) at or after from_i, or ~1 when it is not there. A hit leaves
   at least one byte after the key, so the position past the key is a position of the text. *)
fn find_substr{n,k,f:nat | k <= SZ_MAX}(
    b: !BufN(n),
    s: string,
    klen: int(k),
    from_i: int(f)
):<1> [r:int | ~1 <= r; r + k <= SZ_MAX] int(r) = let
    val m = bufn_len(b)
in
    if from_i <= m then
        search_n(b, m, from_i, klen, airlock_string(s))
    else
        ~1
end

(* The bytes of s before its NUL, at most c of them: a key as long as the text cannot be in it. *)
fun key_len_upto{c,i,l:nat | i <= c; i <= l; c <= SZ_MAX} .<c-i>. (
    s: string(l),
    c: int(c),
    i: int(i)
):<1> [k:nat | i <= k; k <= c] int(k) =
    if i >= c then
        i
    else if string_is_atend_gint(s, i) then
        i
    else
        key_len_upto(s, c, i + 1)

(* A byte of the text (bufn_get). *)
typedef TextByte = [c:nat | c < 256] int(c)

fun scan_char{n,e,i:nat | i <= e; e <= n; e <= SZ_MAX} .<e-i>. (
    b: !BufN(n),
    e: int(e),
    i: int(i),
    ch: TextByte
):<1> [q:nat | i <= q; q <= e] int(q) =
    if i < e then (
        if bufn_get(b, i) = ch then
            i
        else
            scan_char(b, e, i + 1, ch)
    ) else
        i

(* The first ch at or after p, the end of the text when there is none; a p past the text stays. *)
fn skip_to_char{n,p:nat}(b: !BufN(n), p: int(p), ch: TextByte):<1> [q:nat | p <= q] int(q) = let
    val m = bufn_len(b)
in
    if p <= m then scan_char(b, m, p, ch) else p
end

fn space_char(c: TextByte):<1> bool = c = CHAR_SPACE orelse c = CHAR_TAB orelse c = CHAR_LF

fun scan_space{n,e,i:nat | i <= e; e <= n; e <= SZ_MAX} .<e-i>. (
    b: !BufN(n),
    e: int(e),
    i: int(i)
):<1> [q:nat | i <= q; q <= e] int(q) =
    if i >= e then
        i
    else if space_char(bufn_get(b, i)) then
        scan_space(b, e, i + 1)
    else
        i

macdef CONF_INT_MAX = 2147483647

(* The digits from i on as a number; ~1 when the number does not fit an int
   (the caller rejects it: ConfOutOfRange). *)
fun scan_digits{n,e,i:nat | i <= e; e <= n; e <= SZ_MAX} .<e-i>. (
    b: !BufN(n),
    e: int(e),
    i: int(i),
    acc: [a:nat | a <= I32_MAX] int(a)
):<> [v:int | ~1 <= v; v <= I32_MAX] int(v) =
    if i >= e then
        acc
    else let
        val c = bufn_get(b, i)
    in
        if c < CHAR_ZERO then
            acc
        else if c > CHAR_NINE then
            acc
        else let
            val digit = arith_sub(c, CHAR_ZERO)
            (* the largest acc that takes this digit inside an int *)
            val most = arith_ndiv(arith_sub(CONF_INT_MAX, digit), 10)
        in
            if acc <= most then
                scan_digits(b, e, i + 1, arith_add(arith_mul(acc, 10), digit))
            else
                ~1
        end
    end

fn digit_at{n,m,i:nat | i <= m; m <= n}(b: !BufN(n), m: int(m), i: int(i)):<1> bool =
    if i < m then (let
        val c = bufn_get(b, i)
    in
        c >= CHAR_ZERO andalso c <= CHAR_NINE
    end) else
        false

fn past_colon{m,c:nat | c <= m; m <= SZ_MAX}(m: int(m), c: int(c)):<> [q:nat | q <= m] int(q) =
    if c < m then c + 1 else c

(* A number of the file: digits up to the int limit, and a sign. *)
typedef ConfNumber = [v:int | ~I32_MAX <= v; v <= I32_MAX] int(v)

(* A number field: its value, absent, or why it cannot be read. *)
datavtype ConfInt =
      IntAt of (ConfNumber)
    | IntBad of (ConfReason)

fn signed_at{n,m,s:nat | s <= m; m <= n; m <= SZ_MAX}(
    b: !BufN(n),
    m: int(m),
    start: int(s)
):<1> ConfInt =
    if start < m then (let
        val neg = bufn_get(b, start) = CHAR_MINUS
        val first = (if neg then start + 1 else start): [f:nat | f <= m] int(f)
    in
        if not(digit_at(b, m, first)) then
            IntBad(ConfNotNumber())
        else let
            val v = scan_digits(b, m, first, 0)
        in
            if v < 0 then
                IntBad(ConfOutOfRange())
            else
                IntAt(if neg then arith_neg(v) else v)
        end
    end) else
        IntBad(ConfAbsent())

(* The number after the colon that follows pos (the end of a key). *)
fn int_after{n,p:nat}(b: !BufN(n), p: int(p)):<1> ConfInt = let
    val m = bufn_len(b)
in
    if p <= m then
        signed_at(b, m, scan_space(b, m, past_colon(m, scan_char(b, m, p, CHAR_COLON))))
    else
        IntBad(ConfAbsent())
end

(* The number of the key from the position from on. *)
fn int_field_from{n,k,f:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    from: int(f)
):<1> ConfInt = let
    val pos = find_substr(b, key, klen, from)
in
    if pos < 0 then
        IntBad(ConfAbsent())
    else
        int_after(b, pos + klen)
end

(* The number of the first key in [from, before): a key at or past before is absent. *)
fn int_field_in{n,k,f,w:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    from: int(f),
    before: int(w)
):<1> ConfInt = let
    val pos = find_substr(b, key, klen, from)
in
    if pos < 0 then
        IntBad(ConfAbsent())
    else if pos >= before then
        IntBad(ConfAbsent())
    else
        int_after(b, pos + klen)
end

fn int_field{n,k:nat | k <= SZ_MAX}(b: !BufN(n), key: string, klen: int(k)):<1> ConfInt =
    int_field_from(b, key, klen, 0)

(* Appends one rejection at the end, so the log keeps the order of the file. *)
fun reject_push_in{n:nat} .<n>. (
    rj: &ConfRejects(n) >> ConfRejects(n + 1),
    kind: string,
    why: ConfReason,
    fallback: string
):<!wrt> void =
    case+ rj of
    | ~ConfRejectsNil() => rj := ConfRejectsCons(kind, why, fallback, ConfRejectsNil())
    | @ConfRejectsCons(k, w, f, rest) => let
            val () = reject_push_in(rest, kind, why, fallback)
            prval () = fold@(rj)
        in
            ()
        end

fn reject_push(
    rj: &ConfRejectList >> ConfRejectList,
    kind: string,
    why: ConfReason,
    fallback: string
):<!wrt> void = reject_push_in(rj, kind, why, fallback)

fun rejects_free{n:nat} .<n>. (r: ConfRejects(n)):<> void =
    case+ r of
    | ~ConfRejectsNil() => ()
    | ~ConfRejectsCons(k, w, f, rest) => rejects_free(rest)

implement conf_rejects_free(r) = rejects_free(r)

fun push_range{n,i,j:nat | i <= j; j <= n; j <= SZ_MAX} .<j-i>. (
    dst: &Buf >> Buf,
    src: !BufN(n),
    i: int(i),
    j: int(j)
):<1> void =
    if i < j then let
        val () = buf_push(dst, bufn_get(src, i))
    in
        push_range(dst, src, i + 1, j)
    end else
        ()

fn string_from{n,m,s:nat | s <= m; m <= n; m <= SZ_MAX}(
    b: !BufN(n),
    m: int(m),
    start: int(s),
    dst: &Buf >> Buf
):<1> bool = let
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

fn extract_str_after{n,p:nat}(b: !BufN(n), pos: int(p), dst: &Buf >> Buf):<1> bool = let
    val m = bufn_len(b)
in
    if pos <= m then let
        val i = scan_char(b, m, pos, CHAR_QUOTE)
    in
        if i >= m then
            false
        else
            string_from(b, m, i + 1, dst)
    end else
        false
end

implement conf_active_vault(content) = let
    val pos = find_substr(content, KEY_ACTIVE_VAULT, KEY_ACTIVE_VAULT_LEN, 0)
in
    if pos < 0 then
        VaultNotNamed(ConfAbsent())
    else let
        var path = buf_make(BUF_SZ_PATH)
    in
        if extract_str_after(content, pos + KEY_ACTIVE_VAULT_LEN, path) then
            VaultNamed(path)
        else let
            val () = buf_free(path)
        in
            VaultNotNamed(ConfMalformed())
        end
    end
end

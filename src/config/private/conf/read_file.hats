staload "os/fs_buf.sats"
fun read_file(path: string, dst: &Buf >> Buf): bool = let
  val sz = fs_size(path)
in
  if sz <= 0 orelse sz > MAX_CONF_FILE_SIZE then false
  else let
    val fd = fs_open_read(path)
  in
    if fd < 0 then false
    else let
      val () = buffer_clear(dst)
      val () = buf_ensure(dst, iadd(sz, 1))
      val n = fs_read_buf(fd, dst, sz)
      val () = fs_close(fd)
      val ok = buf_set_len_checked(dst, if igt(n, 0) then n else 0)
    in
      igt(n, 0) andalso ok
    end
  end
end

fun write_file(path: string, src: !Buf): int = let
  val n = buf_len(src)
in
  fs_write_buf(path, src, n)
end

fun write_checked(event: string, path: string, src: !Buf): void =
  if ieq(write_file(path, src), 1) then () else report_failure(event, path)

fun ensure_dir(path: string): bool =
  if ine(fs_exists(path), 0) then true
  else if ieq(fs_mkdir(path), 0) then true
  else if ine(fs_exists(path), 0) then true
  else false

fun init_dirs_sub(base: &Buf >> Buf, home: string, hlen: int): bool =
  if igt(hlen, 0) then let
    val () = buffer_append_string(base, home)
    val () = buffer_append_string(base, "/.config")
    val m1 = ensure_dir(buffer_c_string(base))
    val () = buffer_append_string(base, "/anthracite")
    val m2 = ensure_dir(buffer_c_string(base))
  in
    m1 andalso m2
  end else let
    val () = buffer_append_string(base, ".config")
    val m1 = ensure_dir(buffer_c_string(base))
    val () = buffer_append_string(base, "/anthracite")
    val m2 = ensure_dir(buffer_c_string(base))
  in
    m1 andalso m2
  end

fun init_config_override(base: &Buf >> Buf, path: string): bool = let
  val ()=buffer_append_string(base,path)
in ensure_dir(buffer_c_string(base)) end

implement conf_init_dirs(base) = let
  val () = buffer_clear(base)
  val override = c_getenv("ANTHRACITE_CONFIG_DIR")
  val home = c_getenv("HOME")
  val hlen = c_strlen(home)
in
  if igt(c_strlen(override),0) then init_config_override(base,override)
  else init_dirs_sub(base, home, hlen)
end

(* The scanners read an indexed view of the text (BufN): it holds m bytes inside
   its capacity n and every position below is a static index <= m, so each byte
   read is proven. A dynamic position is parsed once per call (airlock_nat). *)
fun match_n{n,p,i,k:nat | p+k <= n; i <= k} .<k-i>. (b: !BufN(n), p: int(p), s: string, i: int(i), k: int(k)): bool =
  if i < k then (if ieq(bufn_get(b, p+i), c_str_byte(s, i)) then match_n(b, p, s, i+1, k) else false) else true

(* Start positions p .. m-sl-1 are tried. *)
fun search_n{n,m,p,sl:nat | p <= m; m <= n} .<m-p>. (b: !BufN(n), m: int(m), p: int(p), sl: int(sl), s: string): int =
  if p + sl < m then (if match_n(b, p, s, 0, sl) then p else search_n(b, m, p+1, sl, s)) else ~1

fun find_substr{n:nat}(b: !BufN(n), s: string, from_i: int): int = let
  val m = bufn_len(b)
  val [sl:int] sl = airlock_nat(c_strlen(s))
  val p = airlock_nat(from_i)
in if p <= m then search_n(b, m, p, sl, s) else ~1 end

fun scan_char{n,e,i:nat | i <= e; e <= n} .<e-i>. (b: !BufN(n), e: int(e), i: int(i), ch: int): [q:nat | i <= q; q <= e] int(q) =
  if i < e then (if ieq(bufn_get(b, i), ch) then i else scan_char(b, e, i+1, ch)) else i

(* The scan end never passes the text: every caller gives buf_len or a position found inside it. *)
fun skip_in{n,m:nat | m <= n}(b: !BufN(n), m: int(m), i: int, n_end: int, ch: int): int = let
  val p = airlock_nat(i)
  val [e:int] e = airlock_int(n_end)
in if e < 0 then p
  else if e <= m then (if p <= e then scan_char(b, e, p, ch) else p)
  else (if p <= m then scan_char(b, m, p, ch) else p) end

fun skip_to_char{n:nat}(b: !BufN(n), i: int, n_end: int, ch: int): int = skip_in(b, bufn_len(b), i, n_end, ch)

fun space_char(c: int): bool = ieq(c, CHAR_SPACE) orelse ieq(c, CHAR_TAB) orelse ieq(c, CHAR_LF)

fun scan_space{n,e,i:nat | i <= e; e <= n} .<e-i>. (b: !BufN(n), e: int(e), i: int(i)): [q:nat | i <= q; q <= e] int(q) =
  if i < e then (if space_char(bufn_get(b, i)) then scan_space(b, e, i+1) else i) else i

fun scan_digits{n,e,i:nat | i <= e; e <= n} .<e-i>. (b: !BufN(n), e: int(e), i: int(i), acc: int): int =
  if i < e then (let val c = bufn_get(b, i) in
    if ige(c, CHAR_ZERO) andalso ile(c, CHAR_NINE) then scan_digits(b, e, i+1, iadd(imul(acc, 10), isub(c, CHAR_ZERO)))
    else acc end) else acc

fun past_colon{m,c:nat | c <= m}(m: int(m), c: int(c)): [q:nat | q <= m] int(q) = if c < m then c+1 else c

fun signed_at{n,m,s:nat | s <= m; m <= n}(b: !BufN(n), m: int(m), start: int(s), default_val: int): int =
  if start < m then (let val neg = ieq(bufn_get(b, start), CHAR_MINUS)
    val v = (if neg then scan_digits(b, m, start+1, 0) else scan_digits(b, m, start, 0))
    in if neg then isub(0, v) else v end)
  else default_val

fun extract_int_after{n:nat}(b: !BufN(n), pos: int, default_val: int): int = let
  val m = bufn_len(b)
  val p = airlock_nat(pos)
in if p <= m then let
    val after_c = past_colon(m, scan_char(b, m, p, CHAR_COLON))
  in signed_at(b, m, scan_space(b, m, after_c), default_val) end
  else default_val end

fun push_range{n,i,j:nat | i <= j; j <= n} .<j-i>. (dst: &Buf >> Buf, src: !BufN(n), i: int(i), j: int(j)): void =
  if i < j then let val () = buf_push(dst, bufn_get(src, i)) in push_range(dst, src, i+1, j) end else ()

fun string_from{n,m,s:nat | s <= m; m <= n}(b: !BufN(n), m: int(m), start: int(s), dst: &Buf >> Buf): bool = let
  val stop = scan_char(b, m, start, CHAR_QUOTE)
in if stop >= m then false else let
    val () = buffer_clear(dst)
    val () = push_range(dst, b, start, stop)
  in true end end

fun extract_str_after{n:nat}(b: !BufN(n), pos: int, dst: &Buf >> Buf): bool = let
  val m = bufn_len(b)
  val p = airlock_nat(pos)
in if p <= m then let
    val i = scan_char(b, m, p, CHAR_QUOTE)
  in if i >= m then false else string_from(b, m, i+1, dst) end
  else false end

fun parse_active_vault{n:nat}(read_ok: Toggle, content: !BufN(n), dst: &Buf >> Buf): bool =
  if is_on(read_ok) then let
    val pos = find_substr(content, KEY_ACTIVE_VAULT, 0)
  in
    if ige(pos, 0) then extract_str_after(content, iadd(pos, KEY_ACTIVE_VAULT_LEN), dst)
    else false
  end else false

fun read_vaults_json(base: Buf, content: &Buf >> Buf): bool = let
  var vpath = buf_make(BUF_SZ_PATH)
  val () = buffer_append_all(vpath, base)
  val () = buf_free(base)
  val () = buffer_append_string(vpath, "/vaults.json")
  val read_ok = read_file(buffer_c_string(vpath), content)
  val () = buf_free(vpath)
in
  read_ok
end

implement conf_get_active_vault(dst) = let
  val () = buffer_clear(dst)
  var base = buf_make(BUF_SZ_PATH)
  val ok = conf_init_dirs(base)
in
  if not(ok) then let
    val () = buf_free(base)
  in
    false
  end else let
    var content = buf_make(BUF_SZ_CONTENT)
    val read_ok = read_vaults_json(base, content)
    val () = buf_index_var(content)
    val res = parse_active_vault(toggle_of(read_ok), content, dst)
    val () = buf_unindex_var(content)
    val () = buf_free(content)
  in
    res
  end
end

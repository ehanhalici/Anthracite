fn extract_vault_name{n,p:nat}(
    content: !BufN(n),
    p_pos: int(p),
    tmp_p: !Buf,
    tmp_n: &Buf >> Buf
):<1> void = let
    val n_pos = find_substr(content, KEY_NAME, KEY_NAME_LEN, p_pos)
    val () =
        if n_pos >= 0 then (
            if extract_str_after(content, n_pos + KEY_NAME_LEN, tmp_n) then
                ()
            else
                ()
        ) else
            base_name(tmp_p, tmp_n)
in
end

(* The record table grows to hold record idx (bufn_reserve proves the four
   words fit), so the writes carry no run-time index check. *)
fn record_vault_meta(
    meta: &Buf >> Buf,
    cnt: &VaultCnt >> VaultCnt,
    poff: Sz,
    plen: Sz,
    noff: Sz,
    nlen: Sz
):<1> void = let
    val idx = cnt
in
    if idx < VAULTS_MAX then let
        val () = buf_index_var(meta)
        val () = bufn_reserve(meta, VAULT_META_STRIDE_BYTES * (idx + 1))
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_POFF, poff)
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_PLEN, plen)
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_NOFF, noff)
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_NLEN, nlen)
        val () = buf_unindex_var(meta)
        val () = cnt := idx + 1
    in
    end else
        ()
end

fn scan_one_vault{n,p:nat | p + KEY_PATH_LEN <= SZ_MAX}(
    content: !BufN(n),
    p_pos: int(p),
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &VaultCnt >> VaultCnt,
    tmp_p: &Buf >> Buf,
    tmp_n: &Buf >> Buf
):<1> void = let
    val ok_p = extract_str_after(content, p_pos + KEY_PATH_LEN, tmp_p)
    val () = if ok_p then () else ()
    val () = extract_vault_name(content, p_pos, tmp_p, tmp_n)
    val poff = buf_len(paths)
    val plen = buf_len(tmp_p)
    val () = buffer_append_all(paths, tmp_p)
    val noff = buf_len(names)
    val nlen = buf_len(tmp_n)
    val () = buffer_append_all(names, tmp_n)
in
    record_vault_meta(meta, cnt, poff, plen, noff, nlen)
end

(* left bounds the bytes still to scan (len - cursor); every vault entry moves
   the cursor forward by at least KEY_PATH_LEN. *)
fun scan_vaults_rec_left{n,k,c:nat} .<k>. (
    left: int(k),
    content: !BufN(n),
    cursor: int(c),
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &VaultCnt >> VaultCnt,
    tmp_p: &Buf >> Buf,
    tmp_n: &Buf >> Buf
):<1> void =
    if left = 0 then
        ()
    else let
        val p_pos = find_substr(content, KEY_PATH, KEY_PATH_LEN, cursor)
    in
        if p_pos < 0 then
            ()
        else let
            val () = scan_one_vault(content, p_pos, paths, names, meta, cnt, tmp_p, tmp_n)
        in
            scan_vaults_rec_left(
                left - 1,
                content,
                p_pos + KEY_PATH_LEN,
                paths,
                names,
                meta,
                cnt,
                tmp_p,
                tmp_n
            )
        end
    end

(* A cursor at or past the end leaves no bytes to scan: nothing to do. *)
fn scan_vaults_rec{n,c:nat}(
    content: !BufN(n),
    cursor: int(c),
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &VaultCnt >> VaultCnt,
    tmp_p: &Buf >> Buf,
    tmp_n: &Buf >> Buf
):<1> void = let
    val m = bufn_len(content)
in
    if cursor < m then
        scan_vaults_rec_left(m - cursor, content, cursor, paths, names, meta, cnt, tmp_p, tmp_n)
    else
        ()
end

(* The vaults of the table into paths/names, their records into meta; how many there are. *)
fn vaults_collect{n:nat}(
    content: !BufN(n),
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf
):<1> VaultCnt = let
    val () = buffer_clear(paths)
    val () = buffer_clear(names)
    val () = buffer_clear(meta)
    var cnt: VaultCnt = 0
    var tmp_p = buf_make(BUF_SZ_PATH)
    var tmp_n = buf_make(BUF_SZ_NAME)
    val () = scan_vaults_rec(content, 0, paths, names, meta, cnt, tmp_p, tmp_n)
    val () = buf_free(tmp_p)
    val () = buf_free(tmp_n)
in
    cnt
end

implement conf_vaults(content, paths, names, meta) = vaults_collect(content, paths, names, meta)

(* The conf_dir of the entry that starts at p_pos. *)
fn conf_dir_of_entry{n,p:nat}(content: !BufN(n), p_pos: int(p), dst: &Buf >> Buf):<1> bool = let
    val cd_pos = find_substr(content, KEY_CONF_DIR, KEY_CONF_DIR_LEN, p_pos)
in
    if cd_pos >= 0 then
        extract_str_after(content, cd_pos + KEY_CONF_DIR_LEN, dst)
    else
        false
end

(* left bounds the bytes still to scan (len - cur); every vault entry moves the
   cursor forward by at least KEY_PATH_LEN. *)
fun search_conf_dir_rec_left{n,k,c:nat} .<k>. (
    left: int(k),
    content: !BufN(n),
    cur: int(c),
    vault: string,
    dst: &Buf >> Buf,
    pbuf: &Buf >> Buf
):<1> bool =
    if left = 0 then
        false
    else let
        val p_pos = find_substr(content, KEY_PATH, KEY_PATH_LEN, cur)
    in
        if p_pos < 0 then
            false
        else let
            val ok_p = extract_str_after(content, p_pos + KEY_PATH_LEN, pbuf)
            val matches = ok_p andalso cstr_same(buffer_c_string(pbuf), vault)
        in
            if matches then
                conf_dir_of_entry(content, p_pos, dst)
            else
                search_conf_dir_rec_left(left - 1, content, p_pos + KEY_PATH_LEN, vault, dst, pbuf)
        end
    end

(* A cursor at or past the end leaves no bytes to scan: no entry. *)
fn search_conf_dir_rec{n,c:nat}(
    content: !BufN(n),
    cur: int(c),
    vault: string,
    dst: &Buf >> Buf,
    pbuf: &Buf >> Buf
):<1> bool = let
    val m = bufn_len(content)
in
    if cur < m then
        search_conf_dir_rec_left(m - cur, content, cur, vault, dst, pbuf)
    else
        false
end

fn find_vault_conf_dir_impl{n:nat}(
    content: !BufN(n),
    vault: string,
    dst: &Buf >> Buf
):<1> bool = let
    var pbuf = buf_make(BUF_SZ_PATH)
    val found = search_conf_dir_rec(content, 0, vault, dst, pbuf)
    val () = buf_free(pbuf)
in
    found
end

(* The strings of a record; false when one of its ranges is no range of its text (a broken table).
   Record vi of nv: words 4vi..4vi+3 of a table grown to 16nv bytes, so the four reads are proven. *)
fn load_vault_strings{c,vi:nat | 16 * vi + 16 <= c; c <= SZ_MAX}(
    paths: !Buf,
    names: !Buf,
    meta: !BufN(c),
    vi: int(vi),
    p_cur: &Buf >> Buf,
    n_cur: &Buf >> Buf
):<1> bool = let
    val poff = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_POFF)
    val plen = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_PLEN)
    val noff = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_NOFF)
    val nlen = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_NLEN)
    val () = buffer_clear(p_cur)
    val () = buffer_clear(n_cur)
in
    case+ buffer_append_sized(p_cur, paths, poff, plen) of
    | RangeCopied() => (
            case+ buffer_append_sized(n_cur, names, noff, nlen) of
            | RangeCopied() => true
            | RangeOutside() => false
        )
    | RangeOutside() => false
end

fn mark_existing_vault(p_cur: !Buf, vault: string, already_in: &bool >> bool):<1> void =
    if cstr_same(buffer_c_string(p_cur), vault) then
        already_in := true
    else
        ()

fn append_vault_entry(new_json: &Buf >> Buf, vi: Nat, p_cur: !Buf, n_cur: !Buf):<1> void = let
    val () =
        if vi > 0 then
            buffer_append_string(new_json, ",\n")
        else
            ()
    val () = buffer_append_string(new_json, "    {\n      \"path\": \"")
    val () = buffer_append_all(new_json, p_cur)
    val () = buffer_append_string(new_json, "\",\n      \"name\": \"")
    val () = buffer_append_all(new_json, n_cur)
    val () = buffer_append_string(new_json, "\",\n      \"conf_dir\": \"v_")
    val () = buffer_append_integer(new_json, vi)
    val () = buffer_append_string(new_json, "\"\n    }")
in
end

(* Whether every entry was written. vi counts the entries written so far; the measure is the entries
   still to write. *)
fun write_existing_vaults_rec{c,nv,vi:nat | 16 * nv <= c; c <= SZ_MAX; vi <= nv} .<nv-vi>. (
    vi: int(vi),
    nvaults: int(nv),
    paths: !Buf,
    names: !Buf,
    meta: !BufN(c),
    new_json: &Buf >> Buf,
    p_cur: &Buf >> Buf,
    n_cur: &Buf >> Buf,
    vault: string,
    already_in: &bool >> bool
):<1> bool =
    if vi >= nvaults then
        true
    else if load_vault_strings(paths, names, meta, vi, p_cur, n_cur) then let
        val () = mark_existing_vault(p_cur, vault, already_in)
        val () = append_vault_entry(new_json, vi, p_cur, n_cur)
    in
        write_existing_vaults_rec(
            vi + 1,
            nvaults,
            paths,
            names,
            meta,
            new_json,
            p_cur,
            n_cur,
            vault,
            already_in
        )
    end else
        false

fn append_new_vault_entry(new_json: &Buf >> Buf, vault: string, nvaults: VaultCnt):<1> void = let
    val () =
        if nvaults > 0 then
            buffer_append_string(new_json, ",\n")
        else
            ()
    val () = buffer_append_string(new_json, "    {\n      \"path\": \"")
    val () = buffer_append_string(new_json, vault)
    val () = buffer_append_string(new_json, "\",\n      \"name\": \"")
    var bname = buf_make(BUF_SZ_NAME)
    var vbuf = buf_make(BUF_SZ_PATH)
    val () = buffer_append_string(vbuf, vault)
    val () = base_name(vbuf, bname)
    val () = buf_free(vbuf)
    val () = buffer_append_all(new_json, bname)
    val () = buf_free(bname)
    val () = buffer_append_string(new_json, "\",\n      \"conf_dir\": \"v_")
    val () = buffer_append_integer(new_json, nvaults)
    val () = buffer_append_string(new_json, "\"\n    }\n")
in
end

fn append_new_vault_if_needed(
    new_json: &Buf >> Buf,
    already_in: Toggle,
    vault: string,
    nvaults: VaultCnt
):<1> void =
    if is_off(already_in) andalso not(cstr_is_empty(vault)) then
        append_new_vault_entry(new_json, vault, nvaults)
    else let
        val () = buffer_append_string(new_json, "\n")
    in
    end

fn build_vaults_json{c,nv:nat | 16 * nv <= c; c <= SZ_MAX; nv <= VAULTS_MAX}(
    vault: string,
    paths: !Buf,
    names: !Buf,
    meta: !BufN(c),
    nvaults: int(nv)
):<1> Option_vt(Buf) = let
    var new_json = buf_make(BUF_SZ_LARGE)
    val () = buffer_append_string(new_json, "{\n  \"active_vault\": \"")
    val () = buffer_append_string(new_json, vault)
    val () = buffer_append_string(new_json, "\",\n  \"vaults\": [\n")
    var already_in: bool = false
    var p_cur = buf_make(BUF_SZ_PATH)
    var n_cur = buf_make(BUF_SZ_NAME)
    val whole = write_existing_vaults_rec(
        0,
        nvaults,
        paths,
        names,
        meta,
        new_json,
        p_cur,
        n_cur,
        vault,
        already_in
    )
    val () = buf_free(p_cur)
    val () = buf_free(n_cur)
in
    if whole then let
        val () = append_new_vault_if_needed(new_json, toggle_of(already_in), vault, nvaults)
        val () = buffer_append_string(new_json, "  ]\n}\n")
    in
        Some_vt(new_json)
    end else let
        val () = buf_free(new_json)
    in
        None_vt()
    end
end

fn vaults_json_of(
    vault: string,
    paths: Buf,
    names: Buf,
    meta: Buf,
    nv: VaultCnt
):<1> Option_vt(Buf) = let
    var m = meta
    val () = buf_index_var(m)
    val () = bufn_reserve(m, VAULT_META_STRIDE_BYTES * nv)
    val new_json = build_vaults_json(vault, paths, names, m, nv)
    val () = buf_unindex_var(m)
    val () = buf_free(paths)
    val () = buf_free(names)
    val () = buf_free(m)
in
    new_json
end

implement conf_vaults_json(content, vault) = let
    var paths = buf_make(BUF_SZ_PATHS)
    var names = buf_make(BUF_SZ_PATH)
    var meta = buf_make(BUF_SZ_PATH)
    val nvaults = vaults_collect(content, paths, names, meta)
in
    vaults_json_of(vault, paths, names, meta, nvaults)
end

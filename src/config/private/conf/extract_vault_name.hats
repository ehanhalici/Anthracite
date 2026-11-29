fun extract_vault_name{n:nat}(
    content: !BufN(n),
    p_pos: int,
    tmp_p: !Buf,
    tmp_n: &Buf >> Buf
): void = let
    val n_pos = find_substr(content, KEY_NAME, p_pos)
    val () =
        if ige(n_pos, 0) then (
            if extract_str_after(content, iadd(n_pos, KEY_NAME_LEN), tmp_n) then
                ()
            else
                ()
        ) else
            base_name(tmp_p, tmp_n)
in
end

(* The record table grows to hold record idx (bufn_reserve proves the four
   words fit), so the writes carry no run-time index check. *)
fun record_vault_meta(
    meta: &Buf >> Buf,
    cnt: &int >> int,
    poff: int,
    plen: int,
    noff: int,
    nlen: int
): void = let
    val idx = airlock_int(cnt)
in
    if idx < 0 then
        println!("event=conf_vaults status=rejected reason=negative_count value=", idx)
    else let
        val () = buf_index_var(meta)
        val () = bufn_reserve(meta, VAULT_META_STRIDE_BYTES * (idx + 1))
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_POFF, poff)
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_PLEN, plen)
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_NOFF, noff)
        val () = bufn_set32(meta, VAULT_META_STRIDE_WORDS * idx + VAULT_META_FIELD_NLEN, nlen)
        val () = buf_unindex_var(meta)
        val () = cnt := iadd(cnt, 1)
    in
    end
end

fun scan_one_vault{n:nat}(
    content: !BufN(n),
    p_pos: int,
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &int >> int,
    tmp_p: &Buf >> Buf,
    tmp_n: &Buf >> Buf
): void = let
    val ok_p = extract_str_after(content, iadd(p_pos, KEY_PATH_LEN), tmp_p)
    val () = if ok_p then () else ()
    val () = extract_vault_name(content, p_pos, tmp_p, tmp_n)
    val poff = buf_len(paths)
    val plen = buf_len(tmp_p)
    val () = buffer_append_range(paths, tmp_p, 0, plen)
    val noff = buf_len(names)
    val nlen = buf_len(tmp_n)
    val () = buffer_append_range(names, tmp_n, 0, nlen)
in
    record_vault_meta(meta, cnt, poff, plen, noff, nlen)
end

(* left bounds the bytes still to scan (len - cursor); every vault entry moves
   the cursor forward by at least KEY_PATH_LEN. *)
fun scan_vaults_rec_left{n,k:nat} .<k>. (
    left: int(k),
    content: !BufN(n),
    cursor: int,
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &int >> int,
    tmp_p: &Buf >> Buf,
    tmp_n: &Buf >> Buf
): void =
    if left = 0 then
        ()
    else let
        val p_pos = find_substr(content, KEY_PATH, cursor)
    in
        if ilt(p_pos, 0) then
            ()
        else let
            val () = scan_one_vault(content, p_pos, paths, names, meta, cnt, tmp_p, tmp_n)
        in
            scan_vaults_rec_left(
                left - 1,
                content,
                iadd(p_pos, KEY_PATH_LEN),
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
fun scan_vaults_rec{n:nat}(
    content: !BufN(n),
    cursor: int,
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &int >> int,
    tmp_p: &Buf >> Buf,
    tmp_n: &Buf >> Buf
): void = let
    val rest = airlock_int(isub(bufn_len(content), cursor))
in
    if rest > 0 then
        scan_vaults_rec_left(rest, content, cursor, paths, names, meta, cnt, tmp_p, tmp_n)
    else
        ()
end

implement conf_vaults(content, paths, names, meta, cnt) = let
    val () = buffer_clear(paths)
    val () = buffer_clear(names)
    val () = buffer_clear(meta)
    val () = cnt := 0
    var tmp_p = buf_make(BUF_SZ_PATH)
    var tmp_n = buf_make(BUF_SZ_NAME)
    val () = scan_vaults_rec(content, 0, paths, names, meta, cnt, tmp_p, tmp_n)
    val () = buf_free(tmp_p)
in
    buf_free(tmp_n)
end

(* left bounds the bytes still to scan (len - cur); every vault entry moves the
   cursor forward by at least KEY_PATH_LEN. *)
fun search_conf_dir_rec_left{n,k:nat} .<k>. (
    left: int(k),
    content: !BufN(n),
    cur: int,
    vault: string,
    dst: &Buf >> Buf,
    pbuf: &Buf >> Buf
): int =
    if left = 0 then
        0
    else let
        val p_pos = find_substr(content, KEY_PATH, cur)
    in
        if ilt(p_pos, 0) then
            0
        else let
            val ok_p = extract_str_after(content, iadd(p_pos, KEY_PATH_LEN), pbuf)
            val matches = ok_p andalso ieq(c_strcmp(buffer_c_string(pbuf), vault), 0)
        in
            if matches then let
                val cd_pos = find_substr(content, KEY_CONF_DIR, p_pos)
                val ok_cd =
                    if ige(cd_pos, 0) then
                        extract_str_after(content, iadd(cd_pos, KEY_CONF_DIR_LEN), dst)
                    else
                        false
            in
                if ok_cd then 1 else 0
            end else
                search_conf_dir_rec_left(
                    left - 1,
                    content,
                    iadd(p_pos, KEY_PATH_LEN),
                    vault,
                    dst,
                    pbuf
                )
        end
    end

(* A cursor at or past the end leaves no bytes to scan: no entry, 0. *)
fun search_conf_dir_rec{n:nat}(
    content: !BufN(n),
    cur: int,
    vault: string,
    dst: &Buf >> Buf,
    pbuf: &Buf >> Buf
): int = let
    val rest = airlock_int(isub(bufn_len(content), cur))
in
    if rest > 0 then
        search_conf_dir_rec_left(rest, content, cur, vault, dst, pbuf)
    else
        0
end

fun find_vault_conf_dir_impl{n:nat}(content: !BufN(n), vault: string, dst: &Buf >> Buf): bool = let
    var pbuf = buf_make(BUF_SZ_PATH)
    val res = search_conf_dir_rec(content, 0, vault, dst, pbuf)
    val () = buf_free(pbuf)
in
    ieq(res, 1)
end

(* Record vi of nv: words 4vi..4vi+3 of a table grown to 16nv bytes, so the four reads are proven. *)
fun load_vault_strings{c,vi:nat | 16 * vi + 16 <= c}(
    paths: !Buf,
    names: !Buf,
    meta: !BufN(c),
    vi: int(vi),
    p_cur: &Buf >> Buf,
    n_cur: &Buf >> Buf
): void = let
    val poff = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_POFF)
    val plen = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_PLEN)
    val noff = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_NOFF)
    val nlen = bufn_get32(meta, VAULT_META_STRIDE_WORDS * vi + VAULT_META_FIELD_NLEN)
    val () = buffer_clear(p_cur)
    val () = buffer_append_range(p_cur, paths, poff, iadd(poff, plen))
    val () = buffer_clear(n_cur)
    val () = buffer_append_range(n_cur, names, noff, iadd(noff, nlen))
in
end

fun mark_existing_vault(p_cur: !Buf, vault: string, already_in: &int >> int): void =
    if ieq(c_strcmp(buffer_c_string(p_cur), vault), 0) then
        already_in := 1
    else
        ()

fun append_vault_entry(new_json: &Buf >> Buf, vi: int, p_cur: !Buf, n_cur: !Buf): void = let
    val () =
        if igt(vi, 0) then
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

(* vi counts the entries written so far; the measure is the entries still to write. *)
fun write_existing_vaults_rec{c,nv,vi:nat | 16 * nv <= c; vi <= nv} .<nv-vi>. (
    vi: int(vi),
    nvaults: int(nv),
    paths: !Buf,
    names: !Buf,
    meta: !BufN(c),
    new_json: &Buf >> Buf,
    p_cur: &Buf >> Buf,
    n_cur: &Buf >> Buf,
    vault: string,
    already_in: &int >> int
): void =
    if vi < nvaults then let
        val () = load_vault_strings(paths, names, meta, vi, p_cur, n_cur)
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
        ()

fun append_new_vault_entry(new_json: &Buf >> Buf, vault: string, nvaults: int): void = let
    val () =
        if igt(nvaults, 0) then
            buffer_append_string(new_json, ",\n")
        else
            ()
    val () = buffer_append_string(new_json, "    {\n      \"path\": \"")
    val () = buffer_append_string(new_json, vault)
    val () = buffer_append_string(new_json, "\",\n      \"name\": \"")
    var bname = buf_make(BUF_SZ_NAME)
    var vbuf = buf_make(iadd(c_strlen(vault), 1))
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

fun append_new_vault_if_needed(
    new_json: &Buf >> Buf,
    already_in: Toggle,
    vault: string,
    nvaults: int
): void =
    if is_off(already_in) andalso igt(c_strlen(vault), 0) then
        append_new_vault_entry(new_json, vault, nvaults)
    else let
        val () = buffer_append_string(new_json, "\n")
    in
    end

fun build_vaults_json{c,nv:nat | 16 * nv <= c}(
    vault: string,
    paths: !Buf,
    names: !Buf,
    meta: !BufN(c),
    nvaults: int(nv)
): Buf = let
    var new_json = buf_make(BUF_SZ_LARGE)
    val () = buffer_append_string(new_json, "{\n  \"active_vault\": \"")
    val () = buffer_append_string(new_json, vault)
    val () = buffer_append_string(new_json, "\",\n  \"vaults\": [\n")
    var already_in: int = 0
    var p_cur = buf_make(BUF_SZ_PATH)
    var n_cur = buf_make(BUF_SZ_NAME)
    val () = write_existing_vaults_rec(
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
    val () = append_new_vault_if_needed(
        new_json,
        toggle_of(ieq(already_in, 1)),
        vault,
        airlock_int0(nvaults)
    )
    val () = buffer_append_string(new_json, "  ]\n}\n")
in
    new_json
end

fun vaults_json_of{nv:nat}(vault: string, paths: Buf, names: Buf, meta: Buf, nv: int(nv)): Buf = let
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
    var nvaults: int = 0
    val () = conf_vaults(content, paths, names, meta, nvaults)
in
    case+ nat_ix(nvaults) of
    | ~Some_vt(nv) => Some_vt(vaults_json_of(vault, paths, names, meta, nv))
    | ~None_vt() => let
            val () = println!(
                "event=vault_config_save status=rejected reason=negative_vault_count value=",
                nvaults
            )
            val () = buf_free(paths)
            val () = buf_free(names)
            val () = buf_free(meta)
        in
            None_vt()
        end
end

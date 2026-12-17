macdef KEY_BIND_KEY = "\"key\""
macdef KEY_BIND_KEY_LEN = 5
macdef KEY_BIND_CMD = "\"command\""
macdef KEY_BIND_CMD_LEN = 9

fun binding_skipped(rj: &ConfRejectList >> ConfRejectList): void =
    reject_push(rj, "config.keybinding", ConfMalformed(), "keybinding_skipped")

(* One binding read from the file: a proven key sequence and a known command, or "unbind". *)
fun apply_parsed_keybinding(
    kbuf: !Buf,
    cbuf: !Buf,
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
): void =
    case+ keymap_parse_sequence(kbuf, 0, buf_len(kbuf)) of
    | ~None_vt() => binding_skipped(rj)
    | ~Some_vt(seq) =>
        if ieq(c_strcmp(buffer_c_string(cbuf), "unbind"), 0) then
            keymap_unbind(km, seq)
        else let
            val cmd = keymap_cmd_by_name(cbuf, 0, buf_len(cbuf))
        in
            if is_cmd(cmd, CMD_NONE) then
                binding_skipped(rj)
            else if keymap_bind(km, seq, cmd) then
                ()
            else
                reject_push(rj, "config.keybinding", ConfOutOfRange(), "keymap_full")
        end

fun extract_cmd_before{n:nat}(
    content: !BufN(n),
    kpos: int,
    rbrace: int,
    cbuf: &Buf >> Buf
): bool = let
    val cpos = find_substr(content, KEY_BIND_CMD, kpos)
in
    if ige(cpos, 0) andalso ilt(cpos, rbrace) then
        extract_str_after(content, iadd(cpos, KEY_BIND_CMD_LEN), cbuf)
    else
        false
end

fun maybe_apply_parsed(
    ok: bool,
    kbuf: !Buf,
    cbuf: !Buf,
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
): void =
    if ok then
        apply_parsed_keybinding(kbuf, cbuf, km, rj)
    else
        binding_skipped(rj)

fun parse_one_keybinding{n:nat}(
    content: !BufN(n),
    kpos: int,
    rbrace: int,
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
): void = let
    var kbuf = buf_make(BUF_SZ_NAME)
    var cbuf = buf_make(BUF_SZ_NAME)
    val ok_k = extract_str_after(content, iadd(kpos, KEY_BIND_KEY_LEN), kbuf)
    val ok_c = extract_cmd_before(content, kpos, rbrace, cbuf)
    val () = maybe_apply_parsed(ok_k andalso ok_c, kbuf, cbuf, km, rj)
    val () = buf_free(kbuf)
in
    buf_free(cbuf)
end

(* left bounds the bytes still to scan (len - cursor); every binding moves the
   cursor forward by at least KEY_BIND_KEY_LEN. *)
fun parse_keybindings_left{n,k:nat} .<k>. (
    left: int(k),
    content: !BufN(n),
    cursor: int,
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
): void =
    if left = 0 then
        ()
    else let
        val kpos = find_substr(content, KEY_BIND_KEY, cursor)
    in
        if ilt(kpos, 0) then
            ()
        else let
            val rbrace = skip_to_char(content, kpos, bufn_len(content), CHAR_RBRACE)
            val () = parse_one_keybinding(content, kpos, rbrace, km, rj)
        in
            parse_keybindings_left(left - 1, content, iadd(kpos, KEY_BIND_KEY_LEN), km, rj)
        end
    end

implement conf_keybindings_apply(content, km, rj) =
    parse_keybindings_left(bufn_len(content), content, 0, km, rj)

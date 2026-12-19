macdef KEY_BIND_KEY = "\"key\""
#define KEY_BIND_KEY_LEN 5
macdef KEY_BIND_CMD = "\"command\""

#define KEY_BIND_CMD_LEN 9

fn binding_skipped(rj: &ConfRejectList >> ConfRejectList):<!wrt> void =
    reject_push(rj, "config.keybinding", ConfMalformed(), "keybinding_skipped")

(* One binding read from the file: a proven key sequence and a known command, or "unbind". *)
fn apply_parsed_keybinding(
    kbuf: !Buf,
    cbuf: !Buf,
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
):<1> void =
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

fn extract_cmd_before{n,kp,rb:nat}(
    content: !BufN(n),
    kpos: int(kp),
    rbrace: int(rb),
    cbuf: &Buf >> Buf
):<1> bool = let
    val cpos = find_substr(content, KEY_BIND_CMD, KEY_BIND_CMD_LEN, kpos)
in
    if cpos < 0 then
        false
    else if cpos >= rbrace then
        false
    else
        extract_str_after(content, cpos + KEY_BIND_CMD_LEN, cbuf)
end

(* Whether the key and the command of a binding were both read. *)
datatype BindingRead =
      BindingRead
    | BindingUnreadable

(* The two buffers are the binding's own: they are freed here. *)
fn finish_binding(
    read: BindingRead,
    kbuf: Buf,
    cbuf: Buf,
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
):<1> void = let
    val () =
        case+ read of
        | BindingRead() => apply_parsed_keybinding(kbuf, cbuf, km, rj)
        | BindingUnreadable() => binding_skipped(rj)
    val () = buf_free(kbuf)
in
    buf_free(cbuf)
end

fn parse_one_keybinding{n,kp,rb:nat | kp + KEY_BIND_KEY_LEN <= SZ_MAX}(
    content: !BufN(n),
    kpos: int(kp),
    rbrace: int(rb),
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
):<1> void = let
    var kbuf = buf_make(BUF_SZ_NAME)
    var cbuf = buf_make(BUF_SZ_NAME)
    val ok_k = extract_str_after(content, kpos + KEY_BIND_KEY_LEN, kbuf)
    val ok_c = extract_cmd_before(content, kpos, rbrace, cbuf)
    val read =
        if ok_k andalso ok_c then
            BindingRead()
        else
            BindingUnreadable()
in
    finish_binding(read, kbuf, cbuf, km, rj)
end

(* left bounds the bytes still to scan (len - cursor); every binding moves the
   cursor forward by at least KEY_BIND_KEY_LEN. *)
fun parse_keybindings_left{n,k,c:nat} .<k>. (
    left: int(k),
    content: !BufN(n),
    cursor: int(c),
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
):<1> void =
    if left = 0 then
        ()
    else let
        val kpos = find_substr(content, KEY_BIND_KEY, KEY_BIND_KEY_LEN, cursor)
    in
        if kpos < 0 then
            ()
        else let
            val rbrace = skip_to_char(content, kpos, CHAR_RBRACE)
            val () = parse_one_keybinding(content, kpos, rbrace, km, rj)
        in
            parse_keybindings_left(left - 1, content, kpos + KEY_BIND_KEY_LEN, km, rj)
        end
    end

implement conf_keybindings_apply(content, km, rj) =
    parse_keybindings_left(bufn_len(content), content, 0, km, rj)

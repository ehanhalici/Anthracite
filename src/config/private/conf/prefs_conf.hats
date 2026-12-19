(* Global cross-vault PC preferences, <config_dir>/config.json: every field is optional. *)

fn append_choice(json: &Buf >> Buf, key: string, v: int):<1> void = let
    val () = buffer_append_string(json, ",\n  ")
    val () = buffer_append_string(json, key)
    val () = buffer_append_string(json, ": ")
in
    buffer_append_integer(json, v)
end

fun append_run_prefs{k:nat | k <= OPT_COUNT} .<OPT_COUNT-k>. (
    json: &Buf >> Buf,
    run: RunPrefs,
    i: int(k)
):<1> void =
    if i >= OPT_COUNT then
        ()
    else let
        val o = opt_at(i)
        val () = append_choice(json, opt_key(o), opt_get(run, o))
    in
        append_run_prefs(json, run, i + 1)
    end

fn build_prefs_json(
    json: &Buf >> Buf,
    font_px: int,
    doc_font_px: int,
    sidew: int,
    sort: TreeSort,
    run: RunPrefs
):<1> void = let
    val () = buffer_clear(json)
    val () = buffer_append_string(json, "{\n  \"font_px\": ")
    val () = buffer_append_integer(json, font_px)
    val () = buffer_append_string(json, ",\n  \"doc_font_px\": ")
    val () = buffer_append_integer(json, doc_font_px)
    val () = buffer_append_string(json, ",\n  \"sidebar_width\": ")
    val () = buffer_append_integer(json, sidew)
    val () = buffer_append_string(json, ",\n  \"tree_sort\": ")
    val () = buffer_append_integer(json, tree_sort_code(sort))
    val () = append_run_prefs(json, run, 0)
in
    buffer_append_string(json, "\n}\n")
end

implement conf_prefs_json(font_px, doc_font_px, sidew, sort, run) = let
    var json = buf_make(BUF_SZ_CONTENT)
    val () = build_prefs_json(json, font_px, doc_font_px, sidew, sort, run)
in
    json
end

(* One choice of the settings window: absent keeps the default; not a number, malformed or
   outside its range is recorded and keeps it too. *)
fn prefs_choice{n,k:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    o: Opt,
    run: RunPrefs,
    rj: &ConfRejectList >> ConfRejectList
):<1> RunPrefs =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) =>
        if ige(v, opt_min(o)) andalso ile(v, opt_max(o)) then
            opt_set(run, o, v)
        else let
            val () = reject_push(rj, opt_kind(o), ConfOutOfRange(), "prefs_run_default")
        in
            run
        end
    | ~IntBad(why) => let
            val () = reject_present(rj, opt_kind(o), why, "prefs_run_default")
        in
            run
        end

fun prefs_choices{n:nat}{k:nat | k <= OPT_COUNT} .<OPT_COUNT-k>. (
    b: !BufN(n),
    i: int(k),
    run: RunPrefs,
    rj: &ConfRejectList >> ConfRejectList
):<1> RunPrefs =
    if i >= OPT_COUNT then
        run
    else let
        val o = opt_at(i)
        val key = opt_key(o)
        val len = key_len_upto(key, bufn_len(b), 0)
    in
        prefs_choices(b, i + 1, prefs_choice(b, key, len, o, run, rj), rj)
    end

implement prefs_run(b, rj) = prefs_choices(b, 0, run_prefs_default(), rj)

fn rejected_tree_sort(rj: &ConfRejectList >> ConfRejectList, why: ConfReason):<!wrt> TreeSort = let
    val () = reject_push(rj, "config.prefs.tree_sort", why, "prefs_tree_sort_name")
in
    SortNameAsc
end

implement prefs_tree_sort(b, rj) =
    case+ int_field(b, KEY_TREE_SORT, KEY_TREE_SORT_LEN) of
    | ~IntAt(v) =>
        if ige(v, 0) andalso ile(v, 5) then
            tree_sort_of_code(v)
        else
            rejected_tree_sort(rj, ConfOutOfRange())
    | ~IntBad(why) => let
            val () = reject_present(rj, "config.prefs.tree_sort", why, "prefs_tree_sort_name")
        in
            SortNameAsc
        end

(* An absent size leaves the session's; an invalid one takes session_fallback_font_px. *)
fn prefs_px{n,k:nat | k <= SZ_MAX}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    rj: &ConfRejectList >> ConfRejectList
):<1> Option_vt(FontPx) =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) => Some_vt(px_value(v, rj, kind, fallback, session_fallback_font_px()))
    | ~IntBad(why) =>
        if reason_absent(why) then
            None_vt()
        else
            Some_vt(rejected_px(rj, kind, why, fallback, session_fallback_font_px()))

(* An absent or invalid document size follows the editor size (session_with_prefs). *)
fn prefs_doc_px{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> Option_vt(FontPx) =
    case+ int_field(b, KEY_DOC_FONT_PX, KEY_DOC_FONT_PX_LEN) of
    | ~IntAt(v) => px_checked(v, rj, "config.prefs.doc_font_px", "session_fallback_doc_font_px")
    | ~IntBad(why) => let
            val () =
                reject_present(rj, "config.prefs.doc_font_px", why, "session_fallback_doc_font_px")
        in
            None_vt()
        end

(* An invalid width leaves the session's width (prefs_keep_sidew). *)
fn prefs_sidew{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> Option_vt(SideW) =
    case+ int_field(b, KEY_SIDEBAR_WIDTH, KEY_SIDEBAR_WIDTH_LEN) of
    | ~IntAt(v) => sidew_checked(v, rj, "config.prefs.sidew", "prefs_keep_sidew")
    | ~IntBad(why) => let
            val () = reject_present(rj, "config.prefs.sidew", why, "prefs_keep_sidew")
        in
            None_vt()
        end

implement prefs_parse(b, rj) = let
    val px = prefs_px(
        b,
        KEY_FONT_PX,
        KEY_FONT_PX_LEN,
        "config.prefs.font_px",
        "session_fallback_font_px",
        rj
    )
    val dpx = prefs_doc_px(b, rj)
    val sw = prefs_sidew(b, rj)
in
    PrefsOf(px, dpx, sw)
end

fn px_or(o: Option_vt(FontPx), d: FontPx):<> FontPx =
    case+ o of
      ~Some_vt(v) => v
    | ~None_vt() => d

fn sidew_or(o: Option_vt(SideW), d: SideW):<> SideW =
    case+ o of
      ~Some_vt(v) => v
    | ~None_vt() => d

implement session_with_prefs(s, p) =
    case+ s of
    | ~SessionOf(px, dpx, vm, sp, so, sw, act, ri, tabs, od) =>
        case+ p of
        | ~PrefsOf(ppx, pdpx, psw) => let
                val px2 = px_or(ppx, px)
                val dpx2 = px_or(pdpx, px2)
                val sw2 = sidew_or(psw, sw)
            in
                SessionOf(px2, dpx2, vm, sp, so, sw2, act, ri, tabs, od)
            end

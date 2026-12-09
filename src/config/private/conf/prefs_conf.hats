(* Global cross-vault PC preferences, <config_dir>/config.json: every field is optional. *)

fun append_choice(json: &Buf >> Buf, key: string, v: int): void = let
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
): void =
    if i >= OPT_COUNT then
        ()
    else let
        val o = opt_at(i)
        val () = append_choice(json, opt_key(o), opt_get(run, o))
    in
        append_run_prefs(json, run, i + 1)
    end

fun build_prefs_json(
    json: &Buf >> Buf,
    font_p: string,
    font_px: int,
    doc_font_px: int,
    sidew: int,
    sort: TreeSort,
    run: RunPrefs
): void = let
    val () = buffer_clear(json)
    val () = buffer_append_string(json, "{\n  \"font_path\": \"")
    val () = buffer_append_string(json, font_p)
    val () = buffer_append_string(json, "\",\n  \"font_px\": ")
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

implement conf_prefs_json(font_p, font_px, doc_font_px, sidew, sort, run) = let
    var json = buf_make(BUF_SZ_CONTENT)
    val () = build_prefs_json(json, font_p, font_px, doc_font_px, sidew, sort, run)
in
    json
end

(* One choice of the settings window: absent keeps the default; not a number, malformed or
   outside its range is recorded and keeps it too. *)
fun prefs_choice{n,k:nat}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    o: Opt,
    run: RunPrefs,
    rj: &ConfRejectList >> ConfRejectList
): RunPrefs =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) =>
        if ige(v, opt_min(o)) andalso ile(v, opt_max(o)) then
            opt_set(run, o, v)
        else let
            val () = reject_push(rj, opt_kind(o), ConfOutOfRange(), "prefs_run_default")
        in
            run
        end
    | ~IntBad(why) => (
            case+ why of
            | ConfAbsent() => run
            | ConfNotNumber() => let
                    val () = reject_push(rj, opt_kind(o), why, "prefs_run_default")
                in
                    run
                end
            | ConfOutOfRange() => let
                    val () = reject_push(rj, opt_kind(o), why, "prefs_run_default")
                in
                    run
                end
            | ConfMalformed() => let
                    val () = reject_push(rj, opt_kind(o), why, "prefs_run_default")
                in
                    run
                end
        )

fun prefs_choices{n:nat}{k:nat | k <= OPT_COUNT} .<OPT_COUNT-k>. (
    b: !BufN(n),
    i: int(k),
    run: RunPrefs,
    rj: &ConfRejectList >> ConfRejectList
): RunPrefs =
    if i >= OPT_COUNT then
        run
    else let
        val o = opt_at(i)
        val key = opt_key(o)
        val [len:int] len = airlock_int(c_strlen(key))
        val next = (
            if len >= 0 then
                prefs_choice(b, key, len, o, run, rj)
            else
                run
        ): RunPrefs
    in
        prefs_choices(b, i + 1, next, rj)
    end

implement prefs_run(b, rj) = prefs_choices(b, 0, run_prefs_default(), rj)

fun rejected_tree_sort(rj: &ConfRejectList >> ConfRejectList, why: ConfReason): TreeSort = let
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
    | ~IntBad(why) => (
            case+ why of
            | ConfAbsent() => SortNameAsc
            | ConfNotNumber() => rejected_tree_sort(rj, why)
            | ConfOutOfRange() => rejected_tree_sort(rj, why)
            | ConfMalformed() => rejected_tree_sort(rj, why)
        )

fun font_if_named(ok: bool, fp: Buf): Option_vt(Buf) =
    if ok andalso igt(buf_len(fp), 0) then
        Some_vt(fp)
    else let
        val () = buf_free(fp)
    in
        None_vt()
    end

fun font_path_checked(ok: bool, rj: &ConfRejectList >> ConfRejectList): void =
    if ok then
        ()
    else
        reject_push(rj, "config.prefs.font_path", ConfMalformed(), "prefs_keep_font_path")

(* A non-empty font name, or None_vt (absent, empty or not a closed string: the session's name stays). *)
fun prefs_font_path{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList): Option_vt(Buf) = let
    val pos = find_substr(b, KEY_FONT_PATH, 0)
in
    if pos < 0 then
        None_vt()
    else let
        var fp = buf_make(BUF_SZ_PATH)
        val ok = extract_str_after(b, pos + KEY_FONT_PATH_LEN, fp)
        val () = font_path_checked(ok, rj)
    in
        font_if_named(ok, fp)
    end
end

(* An absent size leaves the session's; an invalid one takes session_fallback_font_px. *)
fun prefs_px{n,k:nat}(
    b: !BufN(n),
    key: string,
    klen: int(k),
    kind: string,
    fallback: string,
    rj: &ConfRejectList >> ConfRejectList
): Option_vt(FontPx) =
    case+ int_field(b, key, klen) of
    | ~IntAt(v) => Some_vt(px_value(v, rj, kind, fallback, session_fallback_font_px()))
    | ~IntBad(why) => (
            case+ why of
            | ConfAbsent() => None_vt()
            | ConfNotNumber() =>
                Some_vt(rejected_px(rj, kind, why, fallback, session_fallback_font_px()))
            | ConfOutOfRange() =>
                Some_vt(rejected_px(rj, kind, why, fallback, session_fallback_font_px()))
            | ConfMalformed() =>
                Some_vt(rejected_px(rj, kind, why, fallback, session_fallback_font_px()))
        )

fun prefs_doc_rejected(
    rj: &ConfRejectList >> ConfRejectList,
    why: ConfReason
): Option_vt(FontPx) = let
    val () = reject_push(rj, "config.prefs.doc_font_px", why, "session_fallback_doc_font_px")
in
    None_vt()
end

(* An absent or invalid document size follows the editor size (session_with_prefs). *)
fun prefs_doc_px{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList): Option_vt(FontPx) =
    case+ int_field(b, KEY_DOC_FONT_PX, KEY_DOC_FONT_PX_LEN) of
    | ~IntAt(v) => let
            val p = airlock_int(v)
        in
            if p >= FONT_MIN then (
                if p <= FONT_MAX then
                    Some_vt(p)
                else
                    prefs_doc_rejected(rj, ConfOutOfRange())
            ) else
                prefs_doc_rejected(rj, ConfOutOfRange())
        end
    | ~IntBad(why) => (
            case+ why of
            | ConfAbsent() => None_vt()
            | ConfNotNumber() => prefs_doc_rejected(rj, why)
            | ConfOutOfRange() => prefs_doc_rejected(rj, why)
            | ConfMalformed() => prefs_doc_rejected(rj, why)
        )

fun prefs_sidew_rejected(
    rj: &ConfRejectList >> ConfRejectList,
    why: ConfReason
): Option_vt(SideW) = let
    val () = reject_push(rj, "config.prefs.sidew", why, "prefs_keep_sidew")
in
    None_vt()
end

(* An invalid width leaves the session's width (prefs_keep_sidew). *)
fun prefs_sidew{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList): Option_vt(SideW) =
    case+ int_field(b, KEY_SIDEBAR_WIDTH, KEY_SIDEBAR_WIDTH_LEN) of
    | ~IntAt(v) => let
            val w = airlock_int(v)
        in
            if w >= SIDE_MIN then (
                if w <= PX_MAX_VALUE then
                    Some_vt(w)
                else
                    prefs_sidew_rejected(rj, ConfOutOfRange())
            ) else
                prefs_sidew_rejected(rj, ConfOutOfRange())
        end
    | ~IntBad(why) => (
            case+ why of
            | ConfAbsent() => None_vt()
            | ConfNotNumber() => prefs_sidew_rejected(rj, why)
            | ConfOutOfRange() => prefs_sidew_rejected(rj, why)
            | ConfMalformed() => prefs_sidew_rejected(rj, why)
        )

implement prefs_parse(b, rj) = let
    val fp = prefs_font_path(b, rj)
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
    PrefsOf(fp, px, dpx, sw)
end

fun prefs_font_or(pfp: Option_vt(Buf), fp: Buf): Buf =
    case+ pfp of
    | ~Some_vt(b) => let
            val () = buf_free(fp)
        in
            b
        end
    | ~None_vt() => fp

fun px_or(o: Option_vt(FontPx), d: FontPx): FontPx =
    case+ o of
      ~Some_vt(v) => v
    | ~None_vt() => d

fun sidew_or(o: Option_vt(SideW), d: SideW): SideW =
    case+ o of
      ~Some_vt(v) => v
    | ~None_vt() => d

implement session_with_prefs(s, p) =
    case+ s of
    | ~SessionOf(fp, px, dpx, vm, sp, so, sw, act, ri, tabs, od) => (
            case+ p of
            | ~PrefsOf(pfp, ppx, pdpx, psw) => let
                    val fp2 = prefs_font_or(pfp, fp)
                    val px2 = px_or(ppx, px)
                    val dpx2 = px_or(pdpx, px2)
                    val sw2 = sidew_or(psw, sw)
                in
                    SessionOf(fp2, px2, dpx2, vm, sp, so, sw2, act, ri, tabs, od)
                end
        )

(* left = start positions still to try (n - al - i + 1). *)
fun doc_seek_anchor_run{nD1,tD1:nat}{k:nat} .<k>. (
    left: int(k),
    d: !DocOf(nD1, tD1),
    n: int,
    a: !Buf,
    al: int,
    i: int
): int =
    if left = 0 then
        ~1
    else if doc_seek_sub_at(d, n, a, al, i, 0) then
        i
    else
        doc_seek_anchor_run(left - 1, d, n, a, al, iadd(i, 1))

fun doc_seek_anchor_with_fuel{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    n: int,
    a: !Buf,
    al: int,
    i: int
): int = let
    val [left:int] left = airlock_int(iadd(isub(isub(n, al), i), 1))
in
    (* No start position left to try is the empty range: not found. *)
    if left >= 0 then doc_seek_anchor_run(left, d, n, a, al, i) else ~1
end

fun doc_jump_anchor{nD1,tD1:nat}(
    pf: !Ingress | d: !DocOf(nD1, tD1),
    anchor: &Buf >> _,
    cur_sc: int
): int = let
    val alen = buf_len(anchor)
in
    if igt(alen, 0) then let
        val target = doc_resolve_anchor(d, anchor)
        val pos = if target.found then target.start else ~1
    in
        if ige(pos, 0) then let
            val () = doc_reveal(d, pos)
            val () = doc_set_caret_move(d, pos)
            val line = doc_line_of(d, pos)
            val () = doc_request_jump(d, line)
            val () = doc_set_flash(d, line, ingress_now(pf | ) + UI_NAVIGATION_FLASH_NS)
            val ly = doc_line_y(d, line)
        in
            (* clamp: a target line within 350 pixels of the document top scrolls to 0 *)
            imax(0, isub(ly, 350))
        end else
            cur_sc
    end else
        cur_sc
end

fun take_anchor_if{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    w: int,
    anchor: &Buf >> _,
    go: Toggle
): void =
    if is_on(go) then
        take_anchor(doc, w, anchor)
    else
        buffer_preserve(anchor)

fun take_if{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), w: int, rel: &Buf >> _, go: Toggle): void =
    if is_on(go) then
        take_path(doc, w, rel)
    else
        buffer_preserve(rel)

fun doc_jump_if{nD1,tD1:nat}(
    pf: !Ingress | d: !DocOf(nD1, tD1),
    anchor: &Buf >> _,
    cur_sc: int,
    go: Toggle
): int =
    if is_on(go) then
        doc_jump_anchor(pf | d, anchor, cur_sc)
    else let
        val () = buffer_preserve(anchor)
    in
        cur_sc
    end

(* In place: the jump lands on cell idx (its scroll is updated); past the end
   nothing happens. *)
fun tabs_jump_anchor_at{n:nat} .<n>. (
    pf: !Ingress | ts: &TabList(n) >> TabList(n),
    idx: int,
    anchor: &Buf >> _
): void =
    case+ ts of
    | TNil() => buffer_preserve(anchor)
    | @TCons(doc, path, title, sc, rest) => let
            val nsc = doc_jump_if(pf | doc, anchor, sc, toggle_of(ieq(idx, 0)))
        in
            if ieq(idx, 0) then let
                val () = buffer_preserve(anchor)
                val () = sc := nsc
                prval () = fold@(ts)
            in
                ()
            end else let
                val () = tabs_jump_anchor_at(pf | rest, isub(idx, 1), anchor)
                prval () = fold@(ts)
            in
                ()
            end
        end

fun tabs_jump_anchor(pf: !Ingress | ts: Tabs, idx: int, anchor: &Buf >> _): Tabs = let
    var cells = ts
    val () = tabs_jump_anchor_at(pf | cells, idx, anchor)
in
    cells
end

fun jump_tab_anchor_if(pf: !Ingress | ts: Tabs, anchor: &Buf >> _, go: Toggle): Tabs =
    if is_on(go) then
        tabs_jump_anchor(pf | ts, isub(tabs_len(ts), 1), anchor)
    else let
        val () = buffer_preserve(anchor)
    in
        ts
    end

fun wiki_target_prep{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    vault: !Buf,
    w: int,
    anchor: &Buf >> _,
    shown: &Buf >> _
): int = let
    var rel = buf_make(WIKI_TARGET_PREP_REL_INITIAL_BYTES)
    var full = buf_make(WIKI_TARGET_PREP_FULL_INITIAL_BYTES)
    val has_w = toggle_of(ige(w, 0))
    val () = take_if(doc, w, rel, has_w)
    val () = take_anchor_if(doc, w, anchor, has_w)
    val rlen = buf_len(rel)
    val () = render_resolve(pf | vault, rel, full)
    val () = with_md(full, shown)
    (* a link that may not be used resolves to no path: nothing is opened or made for it *)
    val unresolved = ieq(buf_len(full), 0)
    val rejected = igt(rlen, 0) andalso unresolved
    val () = buf_free(rel)
    val () = buf_free(full)
in
    if rejected then ~1 else rlen
end

(* http, www., mail, ftp: first four bytes; every scheme needs n >= 4, so the capacity test proves the reads. *)
fun scheme_prefix{c:nat}(b: &BufN(c) >> BufN(c2), n: int): #[c2:nat] bool = let
    val () = bufn_reserve(b, 4)
    val b0 = bufn_get(b, 0)
    val b1 = bufn_get(b, 1)
    val b2 = bufn_get(b, 2)
    val b3 = bufn_get(b, 3)
in
    if n >= 7 andalso ieq(b0, 104) andalso ieq(b1, 116) andalso ieq(b2, 116) andalso ieq(b3, 112)
    then
        true
    else if n >= 4
        andalso ieq(b0, 119)
        andalso ieq(b1, 119)
        andalso ieq(b2, 119)
        andalso ieq(b3, CHAR_DOT)
    then
        true
    else if n >= 7
        andalso ieq(b0, 109)
        andalso ieq(b1, CHAR_LOWER_A)
        andalso ieq(b2, 105)
        andalso ieq(b3, 108)
    then
        true
    else if n >= 6
        andalso ieq(b0, 102)
        andalso ieq(b1, 116)
        andalso ieq(b2, 112)
        andalso ieq(b3, CHAR_COLON)
    then
        true
    else
        false
end

fun is_external_prefix(b: &Buf >> _): bool = let
    val n = buf_len(b)
    val () = buf_index_var(b)
    val r = scheme_prefix(b, n)
    val () = buf_unindex_var(b)
in
    r
end

(* The first KLink node from k whose span holds the caret, or ~1; each step
   visits one of the n nodes. *)
fun find_link_run{n,t:nat}{k:nat | k <= n} .<n-k>. (
    doc: !DocOf(n, t),
    n: int(n),
    caret: int,
    k: int(k)
): int =
    if k >= n then
        ~1
    else if ile(doc_node_start_at(doc, k), caret)
        andalso ilt(caret, doc_node_end_at(doc, k))
        andalso is_kind(doc_node_kind_at(doc, k), KLink)
    then
        k
    else
        find_link_run(doc, n, caret, k + 1)

fun find_link{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), caret: int, k: int): int =
    case+ node_ix(doc_node_count(doc), k) of
    | @{found = false, at = _} => ~1
    | @{found = true, at = c} => find_link_run(doc, doc_node_count(doc), caret, c)

fun open_url_if(pf: !Ingress | url: !Buf, go: bool): void =
    if go then
        ingress_open_url(pf | buffer_c_string(url))
    else
        ()

fun handle_link_click{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    lnk: int,
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): int = let
    var url = buf_make(HANDLE_LINK_CLICK_URL_INITIAL_BYTES)
    val () = take_path(doc, lnk, url)
    val is_ext = is_external_prefix(url)
    val () = open_url_if(pf | url, is_ext)
    val () = buf_free(url)
in
    if is_ext then
        ~2
    else
        wiki_target_prep(pf | doc, vault, lnk, anchor, shown)
end

fun tabs_wiki_prep_here{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): int = let
    val caret = doc_caret(doc)
    val lnk = find_link(doc, caret, 0)
in
    if ige(lnk, 0) then
        handle_link_click(pf | doc, lnk, vault, anchor, shown)
    else let
        val w = find_wiki(doc, caret, 0)
    in
        if ilt(w, 0) then
            ~1
        else
            wiki_target_prep(pf | doc, vault, w, anchor, shown)
    end
end

fun tabs_wiki_prep_walk{n:nat} .<n>. (
    pf: !Ingress | ts: !TabList(n),
    idx: int,
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): int =
    case+ ts of
    | TNil() => ~1
    | TCons(doc, path, title, sc, rest) =>
        if ieq(idx, 0) then
            tabs_wiki_prep_here(pf | doc, vault, anchor, shown)
        else
            tabs_wiki_prep_walk(pf | rest, isub(idx, 1), vault, anchor, shown)

fun tabs_wiki_prep(
    pf: !Ingress | ts: !Tabs,
    idx: int,
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): int = tabs_wiki_prep_walk(pf | ts, idx, vault, anchor, shown)

fun tabs_jump_anchor_if(pf: !Ingress | ts: Tabs, idx: int, anchor: &Buf >> _, alen: int): Tabs =
    if igt(alen, 0) then
        tabs_jump_anchor(pf | ts, idx, anchor)
    else let
        val () = buffer_preserve(anchor)
    in
        ts
    end

fun wiki_open_existing(
    pf: !Ingress | ts: Tabs,
    existing: int,
    anchor: &Buf >> _,
    alen: int,
    target_act: &int >> _
): Tabs = let
    val ts2 = tabs_jump_anchor_if(pf | ts, existing, anchor, alen)
    val () = target_act := existing
in
    ts2
end

fun wiki_open_new(
    pf: !Ingress | ts: Tabs,
    anchor: &Buf >> _,
    shown: Buf,
    alen: int,
    target_act: &int >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val ts2 = app_tabs_open_kept(pf | ts, shown, kept)
    val new_idx = isub(tabs_len(ts2), 1)
    val ts3 = tabs_jump_anchor_if(pf | ts2, new_idx, anchor, alen)
    val () = target_act := new_idx
in
    ts3
end

fun doc_jump_anchor{nD1,tD1:nat}(
    pf: !Ingress | d: !DocOf(nD1, tD1),
    anchor: &Buf >> _,
    cur_sc: DocY
): DocY = let
    val alen = buf_len(anchor)
in
    if alen <= 0 then
        cur_sc
    else let
        val target = doc_resolve_anchor(d, anchor)
        val pos = target.start
    in
        if target.found then let
            val () = doc_reveal(d, pos)
            val () = doc_set_caret_move(d, pos)
            val line = doc_line_of(d, pos)
            val () = doc_request_jump(d, line)
            val () = doc_set_flash(d, line, ingress_now(pf | ) + UI_NAVIGATION_FLASH_NS)
            val top = doc_line_top(d, line)
        in
            (* clamp: a target line within 350 pixels of the document top scrolls to 0 *)
            if top > 350LL then top - 350LL else 0LL
        end else
            cur_sc
    end
end

fun take_anchor_if{nD1,tD1:nat}(
    doc: !DocOf(nD1, tD1),
    w: TabIx,
    anchor: &Buf >> _,
    go: Toggle
): void =
    if is_on(go) then
        take_anchor(doc, w, anchor)
    else
        buffer_preserve(anchor)

fun take_if{nD1,tD1:nat}(doc: !DocOf(nD1, tD1), w: TabIx, rel: &Buf >> _, go: Toggle): void =
    if is_on(go) then
        take_path(doc, w, rel)
    else
        buffer_preserve(rel)

fun doc_jump_if{nD1,tD1:nat}(
    pf: !Ingress | d: !DocOf(nD1, tD1),
    anchor: &Buf >> _,
    cur_sc: DocY,
    go: Toggle
): DocY =
    if is_on(go) then
        doc_jump_anchor(pf | d, anchor, cur_sc)
    else let
        val () = buffer_preserve(anchor)
    in
        cur_sc
    end

(* In place: the jump lands on cell idx (its scroll is updated); past the end
   nothing happens. *)
fun tabs_jump_anchor_at{n,i:nat} .<n>. (
    pf: !Ingress | ts: &TabList(n) >> TabList(n),
    idx: int(i),
    anchor: &Buf >> _
): void =
    case+ ts of
    | TNil() => buffer_preserve(anchor)
    | @TCons(doc, path, title, sc, rest) => let
            val nsc = doc_jump_if(pf | doc, anchor, sc, toggle_of(idx = 0))
        in
            if idx = 0 then let
                val () = buffer_preserve(anchor)
                val () = sc := nsc
                prval () = fold@(ts)
            in
                ()
            end else let
                val () = tabs_jump_anchor_at(pf | rest, arith_sub(idx, 1), anchor)
                prval () = fold@(ts)
            in
                ()
            end
        end

fun tabs_jump_anchor(pf: !Ingress | ts: Tabs, idx: TabIx, anchor: &Buf >> _): Tabs =
    if idx < 0 then
        ts
    else let
        var cells = ts
        val () = tabs_jump_anchor_at(pf | cells, idx, anchor)
    in
        cells
    end

(* Where the link at the caret goes. WikiNowhere: there is none, it may not be used, or it is an
   outside address (opened already); WikiHere: the note it is in; WikiNote: the note at shown;
   WikiUntold: a cut search did not find it (LinkUntold), shown is the link as it is written. *)
datatype WikiTarget =
    | WikiNowhere
    | WikiHere
    | WikiNote
    | WikiUntold

(* rel resolved: shown gets the path of its note. *)
fun wiki_resolve(pf: !Ingress | vault: !Buf, rel: !Buf, shown: &Buf >> _): WikiTarget = let
    var full = buf_make(WIKI_TARGET_PREP_FULL_INITIAL_BYTES)
    val answer = render_resolve(pf | vault, rel, full)
    val () = with_md(full, shown)
    (* a link that may not be used resolves to no path: nothing is opened or made for it *)
    val named = buf_len(full) > 0
    val () = buf_free(full)
in
    case+ answer of
    | LinkUntold() => let
            val () = buffer_append_all(shown, rel)
        in
            WikiUntold()
        end
    | LinkTold() => let
            val () = buffer_preserve(shown)
        in
            if buf_len(rel) = 0 then
                WikiHere()
            else if named then
                WikiNote()
            else
                WikiNowhere()
        end
end

fun wiki_target_prep{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    vault: !Buf,
    w: TabIx,
    anchor: &Buf >> _,
    shown: &Buf >> _
): WikiTarget = let
    var rel = buf_make(WIKI_TARGET_PREP_REL_INITIAL_BYTES)
    val has_w = toggle_of(w >= 0)
    val () = take_if(doc, w, rel, has_w)
    val () = take_anchor_if(doc, w, anchor, has_w)
    val target = wiki_resolve(pf | vault, rel, shown)
    val () = buf_free(rel)
in
    target
end

(* http, www., mail, ftp: first four bytes; every scheme needs n >= 4, so the capacity test proves the reads. *)
fun scheme_prefix{c:nat}(b: &BufN(c) >> BufN(c2), n: Nat): #[c2:nat] bool = let
    val () = bufn_reserve(b, 4)
    val b0 = bufn_get(b, 0)
    val b1 = bufn_get(b, 1)
    val b2 = bufn_get(b, 2)
    val b3 = bufn_get(b, 3)
in
    if n >= 7 andalso b0 = 104 andalso b1 = 116 andalso b2 = 116 andalso b3 = 112 then
        true
    else if n >= 4 andalso b0 = 119 andalso b1 = 119 andalso b2 = 119 andalso b3 = CHAR_DOT then
        true
    else if n >= 7 andalso b0 = 109 andalso b1 = CHAR_LOWER_A andalso b2 = 105 andalso b3 = 108 then
        true
    else if n >= 6 andalso b0 = 102 andalso b1 = 116 andalso b2 = 112 andalso b3 = CHAR_COLON then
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
fun find_link_run{n,t:nat | n <= DOC_NODE_MAX}{k:nat | k <= n} .<n-k>. (
    doc: !DocOf(n, t),
    n: int(n),
    caret: TabIx,
    k: int(k)
): [r:int | ~1 <= r; r < n] int(r) =
    if k >= n then
        ~1
    else if doc_node_start_at(doc, k) <= caret
        andalso caret < doc_node_end_at(doc, k)
        andalso is_kind(doc_node_kind_at(doc, k), KLink)
    then
        k
    else
        find_link_run(doc, n, caret, k + 1)

fun find_link{n,t:nat}(doc: !DocOf(n, t), caret: TabIx): TabIx =
    find_link_run(doc, doc_node_count(doc), caret, 0)

fun handle_link_click{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    lnk: TabIx,
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): WikiTarget = let
    var url: Buf = buf_make(HANDLE_LINK_CLICK_URL_INITIAL_BYTES)
    val () = take_path(doc, lnk, url)
    val is_ext = is_external_prefix(url)
    val () =
        if is_ext then
            ingress_open_url(pf | buffer_c_string(url))
        else
            ()
    val () = buf_free(url)
in
    if is_ext then
        WikiNowhere()
    else
        wiki_target_prep(pf | doc, vault, lnk, anchor, shown)
end

fun tabs_wiki_prep_here{nD1,tD1:nat}(
    pf: !Ingress | doc: !DocOf(nD1, tD1),
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): WikiTarget = let
    val caret = doc_caret(doc)
    val lnk = find_link(doc, caret)
in
    if lnk >= 0 then
        handle_link_click(pf | doc, lnk, vault, anchor, shown)
    else let
        val w = find_wiki(doc, caret)
    in
        if w < 0 then
            WikiNowhere()
        else
            wiki_target_prep(pf | doc, vault, w, anchor, shown)
    end
end

fun tabs_wiki_prep_walk{n,i:nat} .<n>. (
    pf: !Ingress | ts: !TabList(n),
    idx: int(i),
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): WikiTarget =
    case+ ts of
    | TNil() => WikiNowhere()
    | TCons(doc, path, title, sc, rest) =>
        if idx = 0 then
            tabs_wiki_prep_here(pf | doc, vault, anchor, shown)
        else
            tabs_wiki_prep_walk(pf | rest, arith_sub(idx, 1), vault, anchor, shown)

fun tabs_wiki_prep(
    pf: !Ingress | ts: !Tabs,
    idx: TabIx,
    vault: !Buf,
    anchor: &Buf >> _,
    shown: &Buf >> _
): WikiTarget =
    if idx >= 0 then
        tabs_wiki_prep_walk(pf | ts, idx, vault, anchor, shown)
    else
        WikiNowhere()

fun tabs_jump_anchor_if(pf: !Ingress | ts: Tabs, idx: TabIx, anchor: &Buf >> _, alen: Nat): Tabs =
    if alen > 0 then
        tabs_jump_anchor(pf | ts, idx, anchor)
    else let
        val () = buffer_preserve(anchor)
    in
        ts
    end

fun wiki_open_existing(
    pf: !Ingress | ts: Tabs,
    existing: TabIx,
    anchor: &Buf >> _,
    alen: Nat,
    target_act: &TabIx >> _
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
    alen: Nat,
    target_act: &TabIx >> _,
    kept: &ClosedDocs >> _
): Tabs = let
    val ts2 = app_tabs_open_kept(pf | ts, shown, kept)
    val new_idx = arith_sub(tabs_len(ts2), 1)
    val ts3 = tabs_jump_anchor_if(pf | ts2, new_idx, anchor, alen)
    val () = target_act := new_idx
in
    ts3
end

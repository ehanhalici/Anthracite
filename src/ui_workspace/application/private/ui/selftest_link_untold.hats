(* A link in a vault that cannot be searched to its end. The vault is a name longer than a file name may
   be: opening it fails, and not because it is not there. *)
fun untold_vault_name{n:nat} .<n>. (path: &Buf >> _, left: int(n)): void =
    if left = 0 then
        ()
    else let
        val () = buf_push(path, CHAR_LOWER_A)
    in
        untold_vault_name(path, left - 1)
    end

fun selftest_untold_state(pf: !Ingress | root: string): App_record = let
    var vault = need_path_in(root, "")
    val () = untold_vault_name(vault, 300)
    val () = buf_terminate(vault)
    var document: Doc = doc_open()
    val () = doc_insert(document, c_str_ptr("[[yok]]\n"), 8)
    val () = doc_set_caret_move(document, 2)
in
    selftest_app_make(
        pf | vault,
        TCons(document, buf_make(0), buf_make(0), 0LL, TNil()),
        ViewEdit()
    )
end

fun untold_notice_is(s: &App_record >> _, expected: string): bool = let
    val () = buf_terminate(s.notice)
    val same = cstr_same(buf_cstr(s.notice), expected)
    val () = buffer_clear(s.notice)
in
    same
end

(* The click opens no tab, and the notice line names the link and why. *)
fun selftest_untold_click(pf: !Ingress | s: &App_record >> _, new_tab: Toggle): bool = let
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    var target: TabIx = 0
    val ts1 = app_wiki_go(pf | s, ts0, 0, new_tab, target)
    val untitled = buf_make(0)
    val path_kept = tabs_len(ts1) = 1 andalso tabs_idx_path_eq(ts1, 0, untitled)
    val () = buf_free(untitled)
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = pending_work_publish(tabs_free(ph))
in
    path_kept
        andalso target = ~1
        andalso untold_notice_is(s, "Not açılmadı: kasa tam okunamadı: yok")
end

(* A link followed inside a preview box, or inside an embed, is told of the same way. *)
fun selftest_untold_nested(pf: !Ingress | s: &App_record >> _): bool = let
    var anchor = buf_make(0)
    val () = link_peek_go(pf | s, EmbedNavigationUntold(), selftest_bound_text("ic"), anchor)
    val peeked = untold_notice_is(s, "Not açılmadı: kasa tam okunamadı: ic")
    val ts0 = s.tabs
    val () = s.tabs := TNil()
    var target: TabIx = 0
    val ts1 = app_embedded_dispatch_in_place(
        pf | s,
        ts0,
        0,
        EmbedNavigationUntold(),
        selftest_bound_text("ic"),
        anchor,
        target
    )
    val ph = s.tabs
    val () = s.tabs := ts1
    val () = pending_work_publish(tabs_free(ph))
    val () = buf_free(anchor)
    val embedded = untold_notice_is(s, "Not açılmadı: kasa tam okunamadı: ic")
in
    peeked andalso embedded andalso target = ~1 andalso tabs_len(s.tabs) = 1
end

fun selftest_link_untold(pf: !Ingress | root: string): natLte(1) = let
    var s: App_record = selftest_untold_state(pf | root)
    val in_place = selftest_untold_click(pf | s, Off)
    val new_tab = selftest_untold_click(pf | s, On)
    val nested = selftest_untold_nested(pf | s)
    val () = selftest_search_release(s)
    val () =
        println!("event=link_untold in_place=", in_place, " new_tab=", new_tab, " nested=", nested)
in
    if in_place andalso new_tab andalso nested then
        1
    else
        0
end

(* ---- What an earlier save left in the vault ----------------------------------------

   Before the vault's notes are opened: the texts that saves which did not come to their end left beside the
   notes become notes of their own (ingress/note_recovery.sats), and the notice line names one of them.
   The tree shows them all, and each has a line in the log. *)
fun notice_recovered(notice: &Buf >> _, notes: RecoveredNotes): void = let
    val () = (
        case+ notes of
        | RecoveredNil() => ()
        | RecoveredCons(path, RecoveredNil()) =>
            external_notice(notice, "Yarım kalan kayıttan kurtarıldı: ", path)
        | RecoveredCons(path, RecoveredCons(_, _)) =>
            external_notice(notice, "Yarım kalan kayıtlardan kurtarıldı, biri: ", path)
    ): void
in
    recovered_free(notes)
end

fun vault_notes_recovered(pf: !Ingress | notice: &Buf >> _, vault: !Buf): void =
    notice_recovered(notice, ingress_recover_notes(pf | vault))

fun init_vault_tabs(
    pf: !Ingress | vb: !Buf,
    f_vsel: Toggle,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored =
    if buf_len(vb) = 0 orelse is_on(f_vsel) then
        no_vault_tabs(pf | tab_pane, open_dirs)
    else let
        val () = config_set_active_vault(pf | buffer_c_string(vb))
    in
        load_vault_tabs(pf | buffer_c_string(vb), tab_pane, open_dirs)
    end

fun switch_vault_tabs(
    pf: !Ingress | notice: &Buf >> _,
    old_tabs: Tabs,
    target: string,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored = let
    val () = app_save_unsaved(pf | notice, old_tabs)
    val () = pending_work_publish(tabs_free(old_tabs))
in
    load_vault_tabs(pf | target, tab_pane, open_dirs)
end

fun vault_switch_begin(pf: !Ingress | s: &App_record >> _, target: string): void = let
    val () = session_flush(pf | s)
    val () = buffer_clear(s.vault)
    val () = buffer_append_string(s.vault, target)
    val () = config_set_active_vault(pf | target)
in
end

fun reset_index_state(s: &App_record >> _): void = let
    val () = search_job_clear(s)
    val () = s.search_catalog := CatalogStale
    val () = buffer_clear(s.query)
    val () = buffer_clear(s.hits)
    val () = buffer_clear(s.hmeta)
    val () = s.hn := 0
    val () = ix_files_clear(s.ixf);
    val () = buffer_clear(s.ixp)
    val () = buffer_clear(s.ixq);
    val () = buffer_clear(s.hjump)
    val () = s.jump_line := ~1;
    val () = s.jump_col := 0
    val () = s.scope := SEARCH_SCOPE_VAULT;
    val () = s.hscroll := 0
in
    s.search_state := SEARCH_IDLE
end

fun vault_switch_finish(s: &App_record >> _, r: Restored): void = let
    val @(new_t, fpx, dfpx, vm, sp, side_open, sidew, act, righti) = r
    val ph = s.tabs
    val () = s.tabs := new_t
    val () = pending_work_publish(tabs_free(ph))
    val () = s.fontpx := fpx
    val () = s.doc_fontpx := dfpx
    val () = s.btnw := 0
    val () = s.viewmode := vm
    val () = s.split := toggle_of(sp)
    val () = s.active := act
    val () = s.righti := righti
    val () = s.side := (if side_open then SideFiles else SideNone)
    val () = s.sidew := sidew
    (* that is the wide layout; a narrow window makes its own of it (narrow.hats) *)
    val () = s.narrow := Off
    val () = s.list_open := Off
    val () = s.name_open := Off
    val () = (s.treedirty := On; s.search_catalog := CatalogStale)
    val () = s.treescroll := 0
    (* the rows, the selection and the paths kept are those of the vault left behind: the open
       directories are already those of the new vault's session *)
    val () = tree_rows_clear(s)
    val () = tree_select(s, ~1)
    val () = buffer_clear(s.dirs_unseen)
    val () = buffer_clear(s.promptb)
    val () = s.vault_select := Off
    val () = reset_index_state(s)
in
end

fun switch_to_vault(pf: !Ingress | s: &App_record >> _, target: string): void = let
    val () = vault_switch_log(target)
    val () = app_save_everything(pf | s.notice, s.tabs, s.vault)
    val () = vault_switch_begin(pf | s, target)
    val () = vault_notes_recovered(pf | s.notice, s.vault)
    val old_t = s.tabs
    val () = s.tabs := TNil()
    val r = switch_vault_tabs(pf | s.notice, old_t, target, s.tab_pane, s.open_dirs)
    val () = vault_switch_finish(s, r)
    val () = ingress_watch_tree(pf | s.watch, s.vault)
    val () = s.answers_stale := true
    val () = tab_hist_free(s.tab_hists)
    val () = s.tab_hists := tab_hist_sync(THNil(), s.tabs)
in
end

(* The vault to open is left in vb: the one given, else the active one of the settings. On when there
   is none (or it is gone), so the vault picker opens. *)
fun resolve_vault_buffer(pf: !Ingress | vb: &Buf >> Buf): Toggle =
    if buf_len(vb) > 0 then let
        val () = config_set_active_vault(pf | buffer_c_string(vb))
    in
        Off
    end else
        case+ config_active_vault(pf | ) of
        | ~VaultNotNamed(_) => On
        | ~VaultNamed(act) => let
                val s_act = buffer_c_string(act)
                val known =
                    buf_len(act) > 0
                        andalso not(ingress_folder_refused(pf | s_act))
                        andalso ingress_exists(pf | s_act)
                val () =
                    if known then
                        buffer_append_string(vb, s_act)
                    else
                        ()
                val () = buf_free(act)
            in
                toggle_of(not(known))
            end

fun open_resolve_vault(pf: !Ingress | vault: string): @(Buf, Toggle) = let
    var vb = buf_make(OPEN_RESOLVE_VAULT_BUFFER_INITIAL_BYTES)
    val () = buffer_append_string(vb, vault)
    val picker = resolve_vault_buffer(pf | vb)
in
    @(vb, picker)
end

(* The vault of the last time is not open: when the system closed its folder to this program since, that is said. *)
fun notice_closed_vault(pf: !Ingress | notice: &Buf >> _): void =
    case+ config_active_vault(pf | ) of
    | ~VaultNotNamed(_) => ()
    | ~VaultNamed(act) => let
            val () =
                if ingress_folder_refused(pf | buffer_c_string(act)) then
                    external_notice(notice, "Klasöre izin yok: ", act)
                else
                    ()
        in
            buf_free(act)
        end

fun open_scan_vaults(pf: !Ingress | ): @(Buf, Buf, Buf, VaultCnt) = let
    var vpaths = buf_make(OPEN_SCAN_VAULTS_VPATHS_INITIAL_BYTES)
    var vnames = buf_make(OPEN_SCAN_VAULTS_VNAMES_INITIAL_BYTES)
    var vmeta = buf_make(OPEN_SCAN_VAULTS_VMETA_INITIAL_BYTES)
    val vcnt = config_list_vaults(pf | vpaths, vnames, vmeta)
in
    @(vpaths, vnames, vmeta, vcnt)
end

fun app_record_make(
    vb: Buf,
    tabs: Tabs,
    vpaths: Buf,
    vnames: Buf,
    vmeta: Buf,
    vcnt: VaultCnt,
    tab_pane: Buf,
    open_dirs: Buf,
    fpx: FontPx,
    dfpx: FontPx,
    vmode: ViewMode,
    split: Toggle,
    act_idx: TabIx,
    right_idx: TabIx,
    side: Sidebar,
    sidew: PxPos,
    f_vsel: Toggle,
    km: Keymap,
    closed: ClosedDocs,
    now: Instant,
    notice: Buf
): App_record = let
    val th = tab_hist_sync(THNil(), tabs)
in
    @{
        vault = vb,
        tabs = tabs,
        cache = cache_empty(),
        closed = closed,
        active = act_idx,
        righti = right_idx,
        split = split,
        focus = Off,
        side = side,
        fontpx = fpx,
        doc_fontpx = dfpx,
        clip = buf_make(APP_RECORD_MAKE_CLIP_INITIAL_BYTES),
        menu = MenuNone,
        menux = 0,
        menuy = 0,
        drag = DragNone,
        dragi = ~1,
        prompt = PromptNone,
        promptb = buf_make(APP_RECORD_MAKE_PROMPTB_INITIAL_BYTES),
        query = buf_make(APP_RECORD_MAKE_QUERY_INITIAL_BYTES),
        qfocus = Off,
        tree = buf_make(APP_RECORD_MAKE_TREE_INITIAL_BYTES),
        tmeta = buf_make(APP_RECORD_MAKE_TMETA_INITIAL_BYTES),
        topen = buf_make(APP_RECORD_MAKE_TOPEN_INITIAL_BYTES),
        tn = 0,
        treescroll = 0,
        tree_seen = buf_make(0),
        tree_seen_n = ~1,
        tree_past = @{view = 0, px = 0},
        tree_lines = buf_make(0),
        tree_fit = @{w = 0, indent = 0, line = 0},
        tree_show = ~1,
        hits = buf_make(APP_RECORD_MAKE_HITS_INITIAL_BYTES),
        hmeta = buf_make(APP_RECORD_MAKE_HMETA_INITIAL_BYTES),
        hn = 0,
        ixf = ix_files_make(),
        ixp = buf_make(APP_RECORD_MAKE_IXP_INITIAL_BYTES),
        ixq = buf_make(APP_RECORD_MAKE_IXQ_INITIAL_BYTES),
        hjump = buf_make(APP_RECORD_MAKE_HJUMP_INITIAL_BYTES),
        jump_line = ~1,
        jump_col = 0,
        scope = SEARCH_SCOPE_VAULT,
        hscroll = 0,
        search_past = @{row = 0, px = 0},
        search_state = SEARCH_IDLE,
        search_pattern = None_vt(),
        search_cursor = 0,
        search_document = 0,
        search_source = @{document = the_null_ptr, generation = ~1},
        search_skipped = false,
        search_catalog = CatalogStale,
        search_layout = search_geometry(18, UI_SIDEBAR_WIDTH, 0),
        sel = ~1,
        sel_unseen = buf_make(256),
        dirs_unseen = buf_make(0),
        treedirty = On,
        paste = Off,
        hiti = ~1,
        downx = ~1,
        downy = ~1,
        scratch = buf_make(APP_RECORD_MAKE_SCRATCH_INITIAL_BYTES),
        imgpath = buf_make(APP_RECORD_MAKE_IMGPATH_INITIAL_BYTES),
        viewmode = vmode,
        vault_select = f_vsel,
        vpaths = vpaths,
        vnames = vnames,
        vmeta = vmeta,
        vcnt = vcnt,
        hoverx = ~1,
        hovery = ~1,
        sidew = sidew,
        btnw = 0,
        modew = 0,
        menuw = 0,
        tb_h = UI_TOPBAR_HEIGHT,
        hdr_h = UI_PANE_HEADER_HEIGHT,
        editor_focused = Off,
        cursor_pane = 0,
        press_on = point_on_none(),
        click_ctrl = Off,
        click_opens = Off,
        tree_flash_row = ~1,
        tree_flash_until_ns = 0LL,
        tab_pane = tab_pane,
        strip_l = tab_strip_memo_none(),
        strip_r = tab_strip_memo_none(),
        open_dirs = open_dirs,
        selected_search_row = ~1,
        flash_until_ns = 0LL,
        now = now,
        fsm = StateIdle(),
        tab_hists = th,
        keymap = km,
        chord_active = Off,
        chord_mods = 0,
        chord_key = 0,
        doc_h_left = 0LL,
        doc_h_right = 0LL,
        doc_vh = 600,
        doc_top_y = UI_DOC_TOP_Y,
        scroll_drag_pane = 0,
        scroll_drag_grab_y = 0,
        pan_start_y = 0,
        pan_start_scroll = 0LL,
        tree_drag_pending = Off,
        last_w = 1100,
        last_h = 720,
        last_click_ns = 0LL,
        last_click_x = ~1,
        last_click_y = ~1,
        last_click_pos = ~1,
        last_click_tab = ~1,
        settings_open = Off,
        settings_tab = SetGeneral,
        settings_scroll = 0,
        settings_drag_px = 18,
        menu_var = MenuVarEditText,
        menu_sub = SubNone,
        menu_sub_x = 0,
        menu_sub_y = 0,
        menu_sub_w = 200,
        menu_tree_idx = ~1,
        paste_plain = Off,
        line_sel = @{caret = 0, mark = 0},
        line_paste = Off,
        field = text_field_none(),
        field_up = Off,
        touch = touch_held_none(),
        narrow = Off,
        wide = @{side = SideNone, sidew = UI_SIDEBAR_WIDTH, split = Off},
        tall_w = 1,
        tall_h = 1,
        list_open = Off,
        card_pages = CardPagesNil(),
        name_open = Off,
        list_at = 0,
        sheet_at = 0,
        sheet_tab = ~1,
        sheet_from = @{line = 0, within = 0LL},
        settings_page = Off,
        tree_sort = SortNameAsc,
        run = run_prefs_default(),
        answers_stale = true,
        tip_key = ~1,
        tip_deadline_ns = 0LL,
        session_due = 0LL,
        peek = link_peek_none(),
        peek_note = PeekNoteNone(),
        peek_rel = buf_make(64),
        peek_anchor = buf_make(32),
        watch = watcher_idle(),
        copies = watcher_idle(),
        merge = MergeClosed(),
        (* no press yet: app_press sets it before its rest reads it *)
        press_hit = @{
            x = 0,
            y = 0,
            sidew = 0,
            button = BtnLeft,
            mods = @{ctrl = false, shift = false, alt = false},
            zone = DownEditor
        },
        work_rate = work_rate_start(),
        notice = notice
    }
end

fun app_fsm_step(s: &App_record >> _, act: EditorAction): void = let
    val next_st = editor_fsm_step(s.fsm, act)
    val () = editor_state_log(editor_fsm_name(next_st))
in
    s.fsm := next_st
end

implement app_open(pf | vault) = let
    val @(vb, f_vsel) = open_resolve_vault(pf | vault)
    val @(vpaths, vnames, vmeta, vcnt) = open_scan_vaults(pf | )
    var tab_pane = buf_make(APP_OPEN_TAB_PANE_INITIAL_BYTES)
    var open_dirs = buf_make(APP_OPEN_OPEN_DIRS_INITIAL_BYTES)
    var notice: Buf = buf_make(0)
    val () =
        case+ f_vsel of
        | On() => notice_closed_vault(pf | notice)
        | Off() => vault_notes_recovered(pf | notice, vb)
    val @(tabs, fpx, dfpx, vmode, sp, side_open, sidew, act_idx, right_idx) =
        init_vault_tabs(pf | vb, f_vsel, tab_pane, open_dirs)
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
    (* The file tree's order and the settings window's choices, from the preferences of
     every vault. *)
    val @(sort, run) = config_load_choices(pf | )
    val r = app_record_make(
        vb,
        tabs,
        vpaths,
        vnames,
        vmeta,
        vcnt,
        tab_pane,
        open_dirs,
        fpx,
        dfpx,
        vmode,
        toggle_of(sp),
        act_idx,
        right_idx,
        (if side_open then SideFiles else SideNone),
        sidew,
        f_vsel,
        km,
        (* ANTHRACITE_TAB_CACHE=0 keeps no closed document: read once, here. *)
        closed_docs_make(toggle_of(ingress_env_switch(
            pf | "ANTHRACITE_TAB_CACHE",
            opt_on(run, OptTabCache),
            "tab_cache_on"
        ))),
        ingress_now(pf | ),
        notice
    )
    var app = APP(r)
    val () =
        case+ app of
        | @APP(s) => let
                val () = s.tree_sort := sort
                val () = s.run := run
                val old = s.watch
                val () = s.watch := ingress_watch_open(pf | )
                val () = ingress_watch_close(old)
                val () = ingress_watch_tree(pf | s.watch, s.vault)
                val old_copies = s.copies
                val () = s.copies := ingress_watch_open(pf | )
                val () = ingress_watch_close(old_copies)
                val () = ingress_watch_copies(pf | s.copies)
            in
                fold@(app)
            end
in
    app
end

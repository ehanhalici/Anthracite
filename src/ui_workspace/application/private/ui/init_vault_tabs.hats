fun init_vault_tabs(
    pf: !Ingress | vb: !Buf,
    f_vsel: Toggle,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored =
    if ieq(buf_len(vb), 0) orelse is_on(f_vsel) then
        no_vault_tabs(pf | tab_pane, open_dirs)
    else let
        val () = config_set_active_vault(pf | buffer_c_string(vb))
    in
        load_vault_tabs(pf | buffer_c_string(vb), tab_pane, open_dirs)
    end

fun switch_vault_tabs(
    pf: !Ingress | old_tabs: Tabs,
    target: string,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored = let
    val () = app_tabs_save_all_physical(pf | old_tabs)
    val () = tabs_free(old_tabs)
in
    load_vault_tabs(pf | target, tab_pane, open_dirs)
end

fun vault_switch_begin(pf: !Ingress | s: &App_record >> _, target: string): void = let
    val () = save_app_session(pf | s)
    val () = buffer_clear(s.vault)
    val () = buffer_append_string(s.vault, target)
    val () = config_set_active_vault(pf | target)
in
end

fun reset_index_state(s: &App_record >> _): void = let
    val () = search_job_clear(s)
    val () = s.search_catalog_ready := false
    val () = buffer_clear(s.query)
    val () = buffer_clear(s.hits)
    val () = buffer_clear(s.hmeta)
    val () = s.hn := 0
    val () = ix_files_clear(s.ixf);
    val () = buffer_clear(s.ixs);
    val () = buffer_clear(s.ixp)
    val () = buffer_clear(s.ixb);
    val () = buffer_clear(s.ixq);
    val () = buffer_clear(s.hjump)
    val () = s.jump_line := ~1;
    val () = s.jump_col := ~1;
    val () = s.jump_fid := ~1
    val () = s.scope := 0;
    val () = s.hscroll := 0;
    val () = s.search_state := 0
in
    s.search_nfiles := 0
end

fun vault_switch_finish(s: &App_record >> _, r: Restored): void = let
    val @(new_t, fp, fpx, dfpx, vm, sp, side_open, sidew, act, righti) = r
    val ph = s.tabs
    val () = s.tabs := new_t
    val () = tabs_free(ph)
    val old_fp = s.font_path
    val () = s.font_path := fp
    val () = buf_free(old_fp)
    val () = s.fontpx := fpx
    val () = s.doc_fontpx := dfpx
    val () = s.btnw := 0
    val () = s.viewmode := vm
    val () = s.split := toggle_of(sp)
    val () = s.active := act
    val () = s.righti := righti
    val () = s.side := (if side_open then SideFiles else SideNone)
    val () = s.sidew := sidew
    val () = (s.treedirty := On; s.search_catalog_ready := false)
    val () = s.treescroll := 0
    val () = buffer_clear(s.promptb)
    val () = s.vault_select := Off
    val () = reset_index_state(s)
in
end

fun switch_to_vault(pf: !Ingress | s: &App_record >> _, target: string): void = let
    val () = log_info("APP", "switch_to_vault", target)
    val () = app_save_everything(pf | s.tabs, s.vault)
    val () = vault_switch_begin(pf | s, target)
    val old_t = s.tabs
    val () = s.tabs := TNil()
    val r = switch_vault_tabs(pf | old_t, target, s.tab_pane, s.open_dirs)
    val () = vault_switch_finish(s, r)
    val () = ingress_watch_tree(pf | s.watch, s.vault)
    val () = s.answers_stale := true
    val () = tab_hist_free(s.tab_hists)
    val () = s.tab_hists := tab_hist_sync(THNil(), s.tabs)
in
end

fun set_vault_from_active(vb: &Buf >> Buf, out_vsel: &int >> int, s_act: string): void = let
    val () = buffer_append_string(vb, s_act)
    val () = out_vsel := 0
in
end

fun set_vault_from_picker(out_vsel: &int >> int): void = let
    val () = out_vsel := 1
in
end

fun resolve_vault_buffer(pf: !Ingress | vb: &Buf >> Buf, out_vsel: &int >> int): void =
    if ieq(buf_len(vb), 0) then let
        var act = buf_make(RESOLVE_VAULT_BUFFER_ACT_INITIAL_BYTES)
        val found = config_active_vault(pf | act)
        val s_act = buffer_c_string(act)
        val act_ex = igt(buf_len(act), 0) andalso ingress_exists(pf | s_act)
        val () =
            if found andalso act_ex then
                set_vault_from_active(vb, out_vsel, s_act)
            else
                set_vault_from_picker(out_vsel)
        val () = buf_free(act)
    in
        ()
    end else let
        val () = config_set_active_vault(pf | buffer_c_string(vb))
        val () = out_vsel := 0
    in
        ()
    end

(* No font named: the embedded default face when the catalogue holds it, else the first regular one. *)
fun pick_first_font(
    fpath: &Buf >> Buf,
    fnames: &Buf >> _,
    fpaths: !Buf,
    fmeta: &Buf >> _,
    fcnt: int
): void = ui_font_fill_default(fpath, fnames, fpaths, fmeta, fcnt, embedded_font_default_ref())

fun open_resolve_vault(pf: !Ingress | vault: string): @(Buf, int) = let
    var vb = buf_make(OPEN_RESOLVE_VAULT_BUFFER_INITIAL_BYTES)
    val () = buffer_append_string(vb, vault)
    var f_vsel: int = 0
    val () = resolve_vault_buffer(pf | vb, f_vsel)
in
    @(vb, f_vsel)
end

fun open_scan_fonts(): @(Buf, Buf, Buf, int) = let
    var fpaths = buf_make(OPEN_SCAN_FONTS_FPATHS_INITIAL_BYTES)
    var fnames = buf_make(OPEN_SCAN_FONTS_FNAMES_INITIAL_BYTES)
    var fmeta = buf_make(OPEN_SCAN_FONTS_FMETA_INITIAL_BYTES)
    var fcnt: int = 0
    val () = font_list_embedded(fpaths, fnames, fmeta, fcnt)
in
    @(fpaths, fnames, fmeta, fcnt)
end

fun open_scan_vaults(pf: !Ingress | ): @(Buf, Buf, Buf, int) = let
    var vpaths = buf_make(OPEN_SCAN_VAULTS_VPATHS_INITIAL_BYTES)
    var vnames = buf_make(OPEN_SCAN_VAULTS_VNAMES_INITIAL_BYTES)
    var vmeta = buf_make(OPEN_SCAN_VAULTS_VMETA_INITIAL_BYTES)
    var vcnt: int = 0
    val () = config_list_vaults(pf | vpaths, vnames, vmeta, vcnt)
in
    @(vpaths, vnames, vmeta, vcnt)
end

(* The session, then the embedded default face (else the first regular font) when none is named. *)
fun open_init_session(
    pf: !Ingress | vb: !Buf,
    f_vsel: Toggle,
    fnames: &Buf >> _,
    fpaths: !Buf,
    fmeta: &Buf >> _,
    fcnt: int,
    tab_pane: &Buf >> Buf,
    open_dirs: &Buf >> Buf
): Restored = let
    val @(tabs, fp, fpx, dfpx, vm, sp, side_open, sidew, act, righti) =
        init_vault_tabs(pf | vb, f_vsel, tab_pane, open_dirs)
    var fpath = fp
    val () = pick_first_font(fpath, fnames, fpaths, fmeta, fcnt)
in
    @(tabs, fpath, fpx, dfpx, vm, sp, side_open, sidew, act, righti)
end

fun app_record_make(
    vb: Buf,
    tabs: Tabs,
    fpaths: Buf,
    fnames: Buf,
    fmeta: Buf,
    fcnt: int,
    vpaths: Buf,
    vnames: Buf,
    vmeta: Buf,
    vcnt: int,
    tab_pane: Buf,
    open_dirs: Buf,
    fpath: Buf,
    fpx: int,
    dfpx: int,
    vmode: ViewMode,
    sp: bool,
    act_idx: int,
    right_idx: int,
    side_open: bool,
    sidew: PxPos,
    f_vsel: int,
    km: Keymap,
    closed: ClosedDocs,
    now: Instant
): App_record = let
    val th = tab_hist_sync(THNil(), tabs)
in
    @{
        vault = vb,
        tabs = tabs,
        cache = CNil(),
        closed = closed,
        active = act_idx,
        righti = right_idx,
        split = toggle_of(sp),
        focus = Off,
        side = (if side_open then SideFiles else SideNone),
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
        hits = buf_make(APP_RECORD_MAKE_HITS_INITIAL_BYTES),
        hmeta = buf_make(APP_RECORD_MAKE_HMETA_INITIAL_BYTES),
        hn = 0,
        ixf = ix_files_make(),
        ixs = buf_make(APP_RECORD_MAKE_IXS_INITIAL_BYTES),
        ixp = buf_make(APP_RECORD_MAKE_IXP_INITIAL_BYTES),
        ixb = buf_make(APP_RECORD_MAKE_IXB_INITIAL_BYTES),
        ixq = buf_make(APP_RECORD_MAKE_IXQ_INITIAL_BYTES),
        hjump = buf_make(APP_RECORD_MAKE_HJUMP_INITIAL_BYTES),
        jump_line = ~1,
        jump_col = ~1,
        jump_fid = ~1,
        scope = 0,
        hscroll = 0,
        search_state = 0,
        search_nfiles = 0,
        search_pattern = None_vt(),
        search_cursor = 0,
        search_document = 0,
        search_source = @{document = the_null_ptr, generation = ~1},
        search_skipped = false,
        search_catalog_ready = false,
        search_layout = search_geometry(18, UI_SIDEBAR_WIDTH, 0),
        sel = ~1,
        treedirty = On,
        paste = Off,
        hitk = KNone,
        hiti = ~1,
        downx = ~1,
        downy = ~1,
        scratch = buf_make(APP_RECORD_MAKE_SCRATCH_INITIAL_BYTES),
        imgpath = buf_make(APP_RECORD_MAKE_IMGPATH_INITIAL_BYTES),
        viewmode = vmode,
        font_idx = 0,
        fpaths = fpaths,
        fnames = fnames,
        fmeta = fmeta,
        fcnt = fcnt,
        font_path = fpath,
        vault_select = toggle_of(ieq(f_vsel, 1)),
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
        click_was_raw = Off,
        click_ctrl = Off,
        click_link = Off,
        tree_flash_row = ~1,
        tree_flash_until_ns = 0L,
        tab_pane = tab_pane,
        strip_l = tab_strip_memo_none(),
        strip_r = tab_strip_memo_none(),
        open_dirs = open_dirs,
        selected_search_row = ~1,
        flash_until_ns = 0L,
        now = now,
        fsm = StateIdle(),
        tab_hists = th,
        keymap = km,
        chord_active = Off,
        chord_mods = 0,
        chord_key = 0,
        doc_h_left = 0,
        doc_h_right = 0,
        doc_vh = 600,
        doc_top_y = UI_DOC_TOP_Y,
        scroll_drag_pane = 0,
        scroll_drag_grab_y = 0,
        pan_start_y = 0,
        pan_start_scroll = 0,
        tree_drag_pending = Off,
        last_w = 1100,
        last_h = 720,
        last_click_ns = 0L,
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
        tree_sort = SortNameAsc,
        run = run_prefs_default(),
        answers_stale = true,
        tip_key = ~1,
        tip_deadline_ns = 0L,
        peek = link_peek_none(),
        peek_note = PeekNoteNone(),
        peek_rel = buf_make(64),
        peek_anchor = buf_make(32),
        watch = WatcherOf(~1, buf_make(1), buf_make(1), 0, 0),
        copies = WatcherOf(~1, buf_make(1), buf_make(1), 0, 0),
        merge = MergeClosed(),
        (* no press yet: app_press sets it before its rest reads it *)
        press_hit = @{
            x = 0,
            y = 0,
            sidew = 0,
            button = BtnLeft,
            mods = @{ctrl = false, shift = false, alt = false},
            zone = DownEditor,
            inside = Off,
            item = 0
        },
        work_rate = work_rate_start(),
        notice = buf_make(0)
    }
end

fun app_fsm_step(s: &App_record >> _, act: EditorAction): void = let
    val next_st = editor_fsm_step(s.fsm, act)
    val () = log_debug("FSM", "transition", editor_fsm_name(next_st))
in
    s.fsm := next_st
end

implement app_open(pf | vault) = let
    val @(vb, f_vsel) = open_resolve_vault(pf | vault)
    val @(fpaths, fnames0, fmeta0, fcnt) = open_scan_fonts()
    var fnames = fnames0
    var fmeta = fmeta0
    val @(vpaths, vnames, vmeta, vcnt) = open_scan_vaults(pf | )
    var tab_pane = buf_make(APP_OPEN_TAB_PANE_INITIAL_BYTES)
    var open_dirs = buf_make(APP_OPEN_OPEN_DIRS_INITIAL_BYTES)
    val @(tabs, fpath, fpx, dfpx, vmode, sp, side_open, sidew, act_idx, right_idx) = open_init_session(
        pf | vb,
        toggle_of(ieq(f_vsel, 1)),
        fnames,
        fpaths,
        fmeta,
        fcnt,
        tab_pane,
        open_dirs
    )
    var km = keymap_empty()
    val () = config_load_keybindings(pf | km)
    (* The file tree's order and the settings window's choices, from the preferences of
     every vault. *)
    val @(sort, run) = config_load_choices(pf | true)
    val r = app_record_make(
        vb,
        tabs,
        fpaths,
        fnames,
        fmeta,
        fcnt,
        vpaths,
        vnames,
        vmeta,
        vcnt,
        tab_pane,
        open_dirs,
        fpath,
        fpx,
        dfpx,
        vmode,
        sp,
        act_idx,
        right_idx,
        side_open,
        sidew,
        f_vsel,
        km,
        (* ANTHRACITE_TAB_CACHE=0 keeps no closed document: read once, here. *)
        closed_docs_make(toggle_of(ingress_env_switch(
            pf | "ANTHRACITE_TAB_CACHE",
            opt_on(run, OptTabCache),
            "tab_cache_on"
        ))),
        ingress_now(pf | )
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

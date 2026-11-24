fun init_vault_tabs(
  vb: !Buf, f_vsel: Toggle, font_path: &Buf >> Buf,
  out_fpx: &int >> int, out_dfpx: &int >> int, out_vm: &int >> int, out_sp: &int >> int,
  out_act: &int >> int, out_righti: &int >> int,
  out_side_open: &int >> int, out_sidew: &int >> int,
  out_tab_pane: &Buf >> Buf, out_open_dirs: &Buf >> Buf
): Tabs =
  if ieq(buf_len(vb), 0) orelse is_on(f_vsel) then
    init_vault_tabs_empty(out_fpx, out_dfpx, out_vm, out_sp, out_act, out_righti, out_side_open, out_sidew, out_tab_pane, out_open_dirs)
  else let
    val () = conf_set_active_vault(buffer_c_string(vb))
  in
    load_vault_tabs(buffer_c_string(vb), font_path, out_fpx, out_dfpx, out_vm, out_sp, out_act, out_righti, out_side_open, out_sidew, out_tab_pane, out_open_dirs)
  end

fun switch_vault_tabs(
  old_tabs: Tabs, target: string, font_path: &Buf >> Buf,
  out_fpx: &int >> int, out_dfpx: &int >> int, out_vm: &int >> int, out_sp: &int >> int,
  out_act: &int >> int, out_righti: &int >> int,
  out_side_open: &int >> int, out_sidew: &int >> int,
  out_tab_pane: &Buf >> Buf, out_open_dirs: &Buf >> Buf
): Tabs = let
  val () = tabs_save_all_physical(old_tabs)
  val () = tabs_free(old_tabs)
in
  load_vault_tabs(target, font_path, out_fpx, out_dfpx, out_vm, out_sp, out_act, out_righti, out_side_open, out_sidew, out_tab_pane, out_open_dirs)
end

fun vault_switch_begin(s: &App_record >> _, target: string): void = let
  val () = save_app_session(s)
  val () = buffer_clear(s.vault)
  val () = buffer_append_string(s.vault, target)
  val () = conf_set_active_vault(target)
in
end

fun reset_index_state(s: &App_record >> _): void = let
  val ()=search_job_clear(s) val ()=s.search_catalog_ready := false
  val ()=buffer_clear(s.query) val ()=buffer_clear(s.hits) val ()=buffer_clear(s.hmeta) val ()=s.hn := 0
  val () = ix_files_clear(s.ixf); val () = buffer_clear(s.ixs); val () = buffer_clear(s.ixp)
  val () = buffer_clear(s.ixb); val () = buffer_clear(s.ixq); val () = buffer_clear(s.hjump)
  val () = s.jump_line := ~1; val () = s.jump_col := ~1; val () = s.jump_fid := ~1
  val () = s.scope := 0; val () = s.hscroll := 0; val () = s.search_state := 0
in
  s.search_nfiles := 0
end

fun vault_switch_finish(
  s: &App_record >> _, new_t: Tabs, fpx: int, dfpx: int, vm: int, sp: int,
  act: int, righti: int, side_open: int, sidew: int
): void = let
  val ph = s.tabs
  val () = s.tabs := new_t
  val () = tabs_free(ph)
  val () = s.fontpx := fpx
  val () = s.doc_fontpx := dfpx
  val () = s.btnw := 0
  val () = s.viewmode := view_mode_of_code(vm)
  val () = s.split := toggle_of(ieq(sp, 1))
  val () = s.active := act
  val () = s.righti := righti
  val () = s.side := (if ieq(side_open, 1) then SideFiles else SideNone)
  val () = s.sidew := sidew
  val () = (s.treedirty := On; s.search_catalog_ready := false)
  val () = buffer_clear(s.promptb)
  val () = s.vault_select := Off
  val () = reset_index_state(s)
in
end

fun switch_to_vault(s: &App_record >> _, target: string): void = let
  val () = log_info("APP", "switch_to_vault", target)
  val () = vault_switch_begin(s, target)
  val old_t = s.tabs
  val () = s.tabs := TNil()
  var n_fpx: int = 18
  var n_dfpx: int = 18
  var n_vm: int = 0
  var n_sp: int = 0
  var n_act: int = 0
  var n_righti: int = 0
  var n_side_open: int = 1
  var n_sidew: int = UI_SIDEBAR_WIDTH
  val new_t = switch_vault_tabs(old_t, target, s.font_path, n_fpx, n_dfpx, n_vm, n_sp, n_act, n_righti, n_side_open, n_sidew, s.tab_pane, s.open_dirs)
  val () = vault_switch_finish(s, new_t, n_fpx, n_dfpx, n_vm, n_sp, n_act, n_righti, n_side_open, n_sidew)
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
    val found = conf_get_active_vault(act)
    val s_act = buffer_c_string(act)
    val act_ex = igt(buf_len(act), 0) andalso ingress_exists(pf | s_act)
    val () = if found andalso act_ex then set_vault_from_active(vb, out_vsel, s_act)
      else set_vault_from_picker(out_vsel)
    val () = buf_free(act)
  in
    ()
  end else let
    val () = conf_set_active_vault(buffer_c_string(vb))
    val () = out_vsel := 0
  in
    ()
  end

fun font_byte_lower(b: int): int =
  if ige(b, 65) andalso ile(b, 90) then iadd(b, 32) else b

(* b[off, off + 7) is "regular" up to ASCII case; the caller proved off + 7 <= n. *)
fun regular_at{n:nat}{o:nat | o + 7 <= n}(b: !BufN(n), off: int(o)): bool =
  ieq(font_byte_lower(bufn_get(b, off)), 114) andalso
  ieq(font_byte_lower(bufn_get(b, off + 1)), 101) andalso
  ieq(font_byte_lower(bufn_get(b, off + 2)), 103) andalso
  ieq(font_byte_lower(bufn_get(b, off + 3)), 117) andalso
  ieq(font_byte_lower(bufn_get(b, off + 4)), 108) andalso
  ieq(font_byte_lower(bufn_get(b, off + 5)), 97) andalso
  ieq(font_byte_lower(bufn_get(b, off + 6)), 114)

(* The name occupies [o, o + l) inside the capacity, so every window is proven. *)
fun regular_scan{n,o,l:nat | o + l <= n}{p:nat | p <= l} .<l - p>. (
  b: !BufN(n), o: int(o), l: int(l), p: int(p)
): bool =
  if p + 7 > l then false
  else if regular_at(b, o + p) then true
  else regular_scan(b, o, l, p + 1)

fun regular_name{n:nat}(b: &BufN(n) >> BufN(n2), off: int, len: int): #[n2:nat] bool = let
  val [o:int] o = airlock_int(off)
  val [l:int] l = airlock_int(len)
in
  if o < 0 then let
    val () = println! ("event=font_name_scan status=rejected reason=negative_name_offset")
  in false end
  else if l < 0 then let
    val () = println! ("event=font_name_scan status=rejected reason=negative_name_length")
  in false end
  else let
    val () = bufn_reserve(b, o + l)
  in
    regular_scan(b, o, l, 0)
  end
end

fun fname_has_regular(names: &Buf >> _, off: int, len: int): bool = let
  val () = buf_index_var(names)
  val r = regular_name(names, off, len)
  val () = buf_unindex_var(names)
in r end

fun pick_regular_font_idx_m {n:nat} .<n>. (
  rem: int(n), fnames: &Buf >> _, fmeta: &Buf >> _, i: int
): int =
  if rem = 0 then 0
  else (
    case+ path_meta_row(fmeta, i) of
    | ~Some_vt(row) => let
        val ok = ige(row.name_len, 7) andalso fname_has_regular(fnames, row.name_off, row.name_len)
      in
        if ok then i else pick_regular_font_idx_m(rem - 1, fnames, fmeta, iadd(i, 1))
      end
    | ~None_vt() => 0
  )

fun pick_first_font(fpath: &Buf >> Buf, fnames: &Buf >> _, fpaths: !Buf, fmeta: &Buf >> _, fcnt: int): void = let
  val [k:int] k = airlock_int(fcnt)
in
  if ieq(buf_len(fpath), 0) then (
    if k > 0 then let
      val sel = pick_regular_font_idx_m(k, fnames, fmeta, 0)
    in
      case+ path_meta_row(fmeta, sel) of
      | ~Some_vt(row) => buffer_append_range(fpath, fpaths, row.path_off, iadd(row.path_off, row.path_len))
      | ~None_vt() => ()
    end else ()
  ) else ()
end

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

fun open_scan_vaults(): @(Buf, Buf, Buf, int) = let
  var vpaths = buf_make(OPEN_SCAN_VAULTS_VPATHS_INITIAL_BYTES)
  var vnames = buf_make(OPEN_SCAN_VAULTS_VNAMES_INITIAL_BYTES)
  var vmeta = buf_make(OPEN_SCAN_VAULTS_VMETA_INITIAL_BYTES)
  var vcnt: int = 0
  val () = conf_list_vaults(vpaths, vnames, vmeta, vcnt)
in
  @(vpaths, vnames, vmeta, vcnt)
end

fun open_init_session(
  vb: !Buf, f_vsel: Toggle, fnames: &Buf >> _, fpaths: !Buf, fmeta: &Buf >> _, fcnt: int,
  tab_pane: &Buf >> Buf, open_dirs: &Buf >> Buf
): @(Tabs, Buf, int, int, int, int, int, int, int, int) = let
  var fpath = buf_make(OPEN_INIT_SESSION_FPATH_INITIAL_BYTES)
  var fpx: int = 18
  var dfpx: int = 18
  var vmode: int = 0
  var sp: int = 0
  var act_idx: int = 0
  var right_idx: int = 0
  var side_open: int = 1
  var sidew: int = UI_SIDEBAR_WIDTH
  val tabs = init_vault_tabs(vb, f_vsel, fpath, fpx, dfpx, vmode, sp, act_idx, right_idx, side_open, sidew, tab_pane, open_dirs)
  (* why: false means no saved prefs yet; the defaults above stay *)
  val _ = conf_load_prefs(fpath, fpx, dfpx, sidew)
  val () = pick_first_font(fpath, fnames, fpaths, fmeta, fcnt)
in
  @(tabs, fpath, fpx, dfpx, vmode, sp, act_idx, right_idx, side_open, sidew)
end

fun app_record_make(
  vb: Buf, tabs: Tabs, fpaths: Buf, fnames: Buf, fmeta: Buf, fcnt: int,
  vpaths: Buf, vnames: Buf, vmeta: Buf, vcnt: int, tab_pane: Buf, open_dirs: Buf,
  fpath: Buf, fpx: int, dfpx: int, vmode: int, sp: int, act_idx: int, right_idx: int,
  side_open: int, sidew: int, f_vsel: int
): App_record = let
  val th = tab_hist_sync(THNil(), tabs)
  var km = buf_make(2048)
  val () = conf_load_keybindings(km)
in @{
  vault= vb, tabs= tabs, cache= CNil(), closed= ClosedNone(), active= act_idx, righti= right_idx, split= toggle_of(ieq(sp, 1)),
  focus= Off, side= (if ieq(side_open, 1) then SideFiles else SideNone), fontpx= fpx, doc_fontpx= dfpx,
  clip= buf_make(APP_RECORD_MAKE_CLIP_INITIAL_BYTES), menu= MenuNone, menux= 0, menuy= 0, drag= DragNone, dragi= ~1,
  prompt= PromptNone, promptb= buf_make(APP_RECORD_MAKE_PROMPTB_INITIAL_BYTES),
  query= buf_make(APP_RECORD_MAKE_QUERY_INITIAL_BYTES), qfocus= Off,
  tree= buf_make(APP_RECORD_MAKE_TREE_INITIAL_BYTES), tmeta= buf_make(APP_RECORD_MAKE_TMETA_INITIAL_BYTES),
  topen= buf_make(APP_RECORD_MAKE_TOPEN_INITIAL_BYTES), tn= 0, treescroll= 0,
  hits= buf_make(APP_RECORD_MAKE_HITS_INITIAL_BYTES), hmeta= buf_make(APP_RECORD_MAKE_HMETA_INITIAL_BYTES), hn= 0,
  ixf= ix_files_make(), ixs= buf_make(APP_RECORD_MAKE_IXS_INITIAL_BYTES),
  ixp= buf_make(APP_RECORD_MAKE_IXP_INITIAL_BYTES), ixb= buf_make(APP_RECORD_MAKE_IXB_INITIAL_BYTES),
  ixq= buf_make(APP_RECORD_MAKE_IXQ_INITIAL_BYTES), hjump= buf_make(APP_RECORD_MAKE_HJUMP_INITIAL_BYTES),
  jump_line= ~1, jump_col= ~1, jump_fid= ~1, scope= 0, hscroll= 0, search_state= 0, search_nfiles= 0,
  search_pattern= None_vt(), search_cursor= 0, search_document= 0,
  search_source= @{document=the_null_ptr, generation= ~1}, search_skipped= false, search_catalog_ready= false,
  search_layout= search_geometry(18, UI_SIDEBAR_WIDTH, 0), sel= ~1, treedirty= On, paste= Off, hitk= KNone,
  hiti= ~1, downx= ~1, downy= ~1, scratch= buf_make(APP_RECORD_MAKE_SCRATCH_INITIAL_BYTES),
  imgpath= buf_make(APP_RECORD_MAKE_IMGPATH_INITIAL_BYTES), viewmode= view_mode_of_code(vmode), font_idx= 0,
  fpaths= fpaths, fnames= fnames, fmeta= fmeta, fcnt= fcnt, font_path= fpath,
  vault_select= toggle_of(ieq(f_vsel, 1)), vpaths= vpaths, vnames= vnames, vmeta= vmeta, vcnt= vcnt,
  hoverx= ~1, hovery= ~1, sidew= (if igt(sidew, 0) then sidew else UI_SIDEBAR_WIDTH), btnw= 0, modew= 0,
  menuw= 0, tb_h= UI_TOPBAR_HEIGHT, hdr_h= UI_PANE_HEADER_HEIGHT,
  editor_focused= Off, cursor_pane= 0, click_was_raw= Off, click_ctrl= Off,
  tree_flash_row= ~1, tree_flash_until_ns= 0L, tab_pane= tab_pane, open_dirs= open_dirs,
  selected_search_row= ~1, flash_until_ns= 0L, fsm= StateIdle(), tab_hists= th, keymap= km,
  chord_active= Off, chord_mods= 0, chord_key= 0, doc_h_left= 0, doc_h_right= 0, doc_vh= 600, doc_top_y= UI_DOC_TOP_Y,
  scroll_drag_pane= 0, scroll_drag_grab_y= 0, pan_start_y= 0, pan_start_scroll= 0,
  tree_drag_pending= Off, last_w= 1100, last_h= 720,
  last_click_ns= 0L, last_click_x= ~1, last_click_y= ~1, last_click_pos= ~1, last_click_tab= ~1,
  settings_open= Off, settings_tab= SetVault, settings_scroll= 0,
  menu_var= MenuVarEditText, menu_sub= SubNone,
  menu_sub_x= 0, menu_sub_y= 0, menu_sub_w= 200,
  menu_tree_idx= ~1, paste_plain= Off, notice= buf_make(0)
} end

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
  val @(vpaths, vnames, vmeta, vcnt) = open_scan_vaults()
  var tab_pane = buf_make(APP_OPEN_TAB_PANE_INITIAL_BYTES)
  var open_dirs = buf_make(APP_OPEN_OPEN_DIRS_INITIAL_BYTES)
  val @(tabs, fpath, fpx, dfpx, vmode, sp, act_idx, right_idx, side_open, sidew) =
    open_init_session(vb, toggle_of(ieq(f_vsel, 1)), fnames, fpaths, fmeta, fcnt, tab_pane, open_dirs)
  val r = app_record_make(
    vb, tabs, fpaths, fnames, fmeta, fcnt, vpaths, vnames, vmeta, vcnt,
    tab_pane, open_dirs, fpath, fpx, dfpx, vmode, sp, act_idx, right_idx,
    side_open, sidew, f_vsel
  )
in
  APP(r)
end

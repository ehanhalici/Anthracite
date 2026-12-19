(* The configuration files through the ingress door (shell).

   The bytes of every configuration file are read here with ingress_read_file and handed
   to the pure parsers of config/conf.sats; everything written is built there and written
   here with ingress_write_file. Every rejection the parsers record is logged once, here,
   with ingress_reject (event=ingress kind=config.<field> status=rejected ...). *)
staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "ui_workspace/common/ui_common.sats"
staload "config/conf.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_keymap.sats"

(* A configuration file: its bytes, or missing (also for an empty file, and for a file
   ingress rejects: that one is logged, fallback config_missing). *)
datavtype ConfigRead =
      ConfigBytes of Buf
    | ConfigMissing of ()

fun config_read(pf: !Ingress | path: string):<1> ConfigRead
(* Logs every recorded rejection with ingress_reject, in the order of the file. *)
fun config_log_rejects(rj: ConfRejectList):<1> void

(* vaults.json *)
fun config_active_vault(pf: !Ingress | dst: &Buf >> Buf):<1> bool
fun config_list_vaults(
    pf: !Ingress | paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf,
    cnt: &int >> int
):<1> void
fun config_set_active_vault(pf: !Ingress | vault: string):<1> void

(* <vault dir>/session.json: a missing file is session_missing(). *)
fun config_load_session(pf: !Ingress | vault: string):<1> Session
fun config_save_session(
    pf: !Ingress | vault: string,
    font_px: int,
    doc_font_px: int,
    viewmode: int,
    split: int,
    active: int,
    righti: int,
    side_open: int,
    sidew: int,
    tab_pane: !Buf,
    open_dirs: !Buf,
    ts: !Tabs
):<1> void

(* config.json over s; false (s unchanged) when there is no config.json. *)
fun config_load_prefs(pf: !Ingress | s: &Session >> Session):<1> bool
fun config_save_prefs(
    pf: !Ingress | font_px: int,
    doc_font_px: int,
    sidew: int,
    sort: TreeSort,
    run: RunPrefs
):<1> void
(* The file tree's order from config.json (SortNameAsc without one). *)
fun config_load_tree_sort(pf: !Ingress | ):<1> TreeSort
(* The file tree's order and the settings window's choices from config.json, read once;
   the defaults without one. The application's read logs the rejected fields; the earlier
   read that configures the workers (config_load_choices_quiet) does not. *)
fun config_load_choices(pf: !Ingress | ):<1> @(TreeSort, RunPrefs)
fun config_load_choices_quiet(pf: !Ingress | ):<1> @(TreeSort, RunPrefs)

(* keybindings.json: km becomes the defaults with the file's changes; a missing file is
   written with the default bindings. *)
fun config_keybindings_path(pf: !Ingress | dst: &Buf >> Buf):<1> void
fun config_load_keybindings(pf: !Ingress | km: &Keymap >> Keymap):<1> void

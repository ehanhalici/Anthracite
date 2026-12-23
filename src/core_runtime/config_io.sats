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
staload "foundation/pixel.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_keymap.sats"

(* Why there are no bytes of a configuration file: no configuration directory can be made, there is
   no such file, it is empty, or ingress refused it (logged once here, fallback config_missing). *)
datatype ConfigLack =
    | ConfigNoDirectory
    | ConfigNoFile
    | ConfigEmpty
    | ConfigRefused

datavtype ConfigRead =
    | ConfigBytes of Buf
    | ConfigLacking of ConfigLack

fun config_read(pf: !Ingress | path: string):<1> ConfigRead
(* Logs every recorded rejection with ingress_reject, in the order of the file. *)
fun config_log_rejects(rj: ConfRejectList):<1> void

(* vaults.json *)
fun config_active_vault(pf: !Ingress | (*none*) ):<1> ActiveVault
fun config_list_vaults(
    pf: !Ingress | paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf
):<1> VaultCnt
fun config_set_active_vault(pf: !Ingress | vault: string):<1> void

(* <vault dir>/session.json: a missing file is session_missing(). *)
fun config_load_session(pf: !Ingress | vault: string):<1> Session
fun config_save_session(
    pf: !Ingress | vault: string,
    view: SessionView,
    tab_pane: !Buf,
    open_dirs: !Buf,
    ts: !Tabs
):<1> void

(* config.json over s, or why s is unchanged. *)
datavtype PrefsLoad =
    | PrefsLoaded of ()
    | PrefsLacking of ConfigLack

fun config_load_prefs(pf: !Ingress | s: &Session >> Session):<1> PrefsLoad
(* config.json from the choices of the session; a config.json that is there but refused is kept
   (logged, fallback prefs_not_saved). Neither this file nor session.json is written when it holds
   the same bytes already. *)
fun config_save_prefs(
    pf: !Ingress | font_px: FontPx,
    doc_font_px: FontPx,
    sidew: PxNat,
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

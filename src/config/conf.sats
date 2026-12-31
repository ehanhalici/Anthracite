(* The configuration files, as bytes: the proven core only parses and builds them.

   Every file is read by the shell through ingress (src/core_runtime/config_io.sats) and
   reaches this module as an indexed BufN; everything written is built here as a Buf and
   written by the shell. Nothing in this module touches the file system or the environment.

   Files (in the configuration directory, ingress_config_dir):
   - vaults.json: the active vault and the list of vaults with their session directories;
   - <vault dir>/session.json: the session of one vault (config_parse);
   - config.json: the preferences shared by every vault (prefs_parse);
   - keybindings.json: changes to the default keymap (conf_keybindings_apply). *)
staload "mem.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "ui_workspace/common/ui_common.sats"
staload "effect/need.sats"
staload "flag.sats"
staload "data_ast/document/doc.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/commands/ui_keymap.sats"

(* ---- Typed values of a session -------------------------------------------

   The bounds are those of the settings sliders and of the sidebar drag
   (UI_FONT_PX_MIN, UI_FONT_PX_MAX, UI_SIDEBAR_MIN_WIDTH in ui_common.sats); a sidebar width is
   a screen coordinate (Px), at most PX_MAX. *)
#define FONT_MIN 12
#define FONT_MAX 80
#define SIDE_MIN 160
typedef FontPx = [p:int | FONT_MIN <= p; p <= FONT_MAX] int(p)
typedef SideW = [w:int | w >= SIDE_MIN; w <= PX_MAX] int(w)
typedef TabScroll = DocY
(* The line a tab's view starts at; TabScroll is how far it is scrolled off that line (doc_place_of). A file of an older version
   has no line: all is scrolled off the first. *)
typedef TabLine = [l:nat | l < DOC_LINE_MAX] int(l)

datatype TabPane =
      PaneLeft
    | PaneRight

fun tab_pane_code(p: TabPane):<> [c:nat | c <= 1] int(c)

(* The saved tabs, in order: path, line, scroll, pane. *)
datavtype SessionTabs(int) =
    | STabsNil(0) of ()
    | {n:nat} STabsCons(n + 1) of (Buf, TabLine, TabScroll, TabPane, SessionTabs(n))

fun session_tabs_free{n:nat}(ts: SessionTabs(n)):<1> void

(* A session of n saved tabs. The fields, in order:
   font_px, doc_font_px, viewmode, split, side_open, sidew, active, righti (each an index
   of one of the n tabs, None_vt only when there is no tab), tabs, open_dirs (one
   directory per line). *)
datavtype Session =
    | {n:nat} SessionOf of (
          FontPx,
          FontPx,
          ViewMode,
          bool,
          bool,
          SideW,
          Option_vt(natLt(n)),
          Option_vt(natLt(n)),
          SessionTabs(n),
          Buf
      )

fun session_free(s: Session):<1> void

(* ---- Rejections -------------------------------------------------------------

   A field that is absent, not a number, or out of its range is rejected: the parser
   records (kind, reason, fallback) and takes the named fallback below. The shell logs
   every record once with ingress_reject (event=ingress kind=config.<field>
   status=rejected reason=... fallback=session_fallback_<field>). *)
datatype ConfReason =
      ConfAbsent
    | ConfNotNumber
    | ConfOutOfRange
    | ConfMalformed

datavtype ConfRejects(int) =
    | ConfRejectsNil(0) of ()
    | {n:nat} ConfRejectsCons(n + 1) of (string, ConfReason, string, ConfRejects(n))

vtypedef ConfRejectList = [n:nat] ConfRejects(n)

fun conf_rejects_free(r: ConfRejectList):<> void

(* The named fallbacks (session_fallback_<field>):
   font_px      18 (the default editor size)
   doc_font_px  the editor size of the same session
   viewmode     ViewEdit
   split        false (one pane)
   side_open    true (the file sidebar is shown)
   sidew        SIDE_MIN (the narrowest sidebar)
   active       the nearest saved tab: the first for a negative index, the last past the end
   righti       as active
   scroll       0 (the top of the note)
   pane         PaneLeft
   tab          the entry is skipped (its path is not a closed string)
   A "font_path" key left by an earlier version is not read: the face is not a setting. *)
fun session_fallback_font_px():<> FontPx
fun session_fallback_doc_font_px(editor: FontPx):<> FontPx
fun session_fallback_viewmode():<> ViewMode
fun session_fallback_split():<> bool
fun session_fallback_side_open():<> bool
fun session_fallback_sidew():<> SideW

(* On which side of the n saved tabs an index lies that names none of them. *)
datatype TabMiss =
    | TabBeforeFirst
    | TabPastLast

fun session_fallback_active{n:pos}(n: int(n), miss: TabMiss):<1> natLt(n)
fun session_fallback_scroll():<> TabScroll
fun session_fallback_pane():<> TabPane

(* ---- session.json ---------------------------------------------------------- *)

(* The session in b; every invalid field is recorded in rj and takes its fallback. *)
fun config_parse{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> Session
(* The session of a vault without session.json (a new vault): no tab, the defaults,
   a sidebar of 240 pixels. *)
fun session_missing():<1> Session
(* The session before any vault is chosen (the vault picker): a sidebar of
   UI_SIDEBAR_WIDTH pixels. *)
fun session_none():<1> Session

(* What a session writes besides its tabs. The sizes are ones the parser takes back. active and
   righti are the application's tab indices as it holds them (~1 for none), written as they are; the
   parser checks them against the tabs. *)
typedef SessionView = @{
    font_px = FontPx,
    doc_font_px = FontPx,
    viewmode = ViewMode,
    split = Toggle,
    active = TabIx,
    righti = TabIx,
    side_open = Toggle,
    sidew = PxNat
}

fun conf_session_json(view: SessionView, tab_pane: !Buf, open_dirs: !Buf, ts: !Tabs):<1> Buf

(* ---- config.json (preferences of every vault) --------------------------------

   Each field is optional: an absent one leaves the session's value. The fields are
   font_px, doc_font_px, sidebar_width, tree_sort and the
   settings window's choices (RunPrefs and opt_key in ui_common.sats). An invalid one is
   recorded in rj: font_px and doc_font_px take session_fallback_font_px and
   session_fallback_doc_font_px, an invalid sidebar_width leaves the session's width
   (fallback prefs_keep_sidew). A "font_path" key left by an earlier version is not read. *)
datavtype Prefs =
    PrefsOf of (Option_vt(FontPx), Option_vt(FontPx), Option_vt(SideW))

fun prefs_parse{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> Prefs
(* The preferences over the session; without doc_font_px the document size follows the
   editor size. *)
fun session_with_prefs(s: Session, p: Prefs):<> Session
fun conf_prefs_json(
    font_px: FontPx,
    doc_font_px: FontPx,
    sidew: PxNat,
    sort: TreeSort,
    run: RunPrefs
):<1> Buf
(* The file tree's order in config.json (tree_sort, a code 0..5): absent is SortNameAsc, an
   invalid one is recorded in rj and takes the same (prefs_tree_sort_name). *)
fun prefs_tree_sort{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> TreeSort
(* The settings window's choices in config.json: an absent field takes run_prefs_default's,
   an invalid one is recorded in rj and takes the same (prefs_run_default). *)
fun prefs_run{n:nat}(b: !BufN(n), rj: &ConfRejectList >> ConfRejectList):<1> RunPrefs

(* ---- vaults.json ------------------------------------------------------------- *)

(* The active vault's path, or why the table names none: it has no such key (an absent or empty file
   too), or its value is not a closed string. *)
datavtype ActiveVault =
    | VaultNamed of (Buf)
    | VaultNotNamed of (ConfReason)

fun conf_active_vault{n:nat}(b: !BufN(n)):<1> ActiveVault

(* clamp: at most VAULTS_MAX vaults are recorded (the table of 16 bytes each stays within SZ_MAX,
   past it the process would end as for any buffer past SZ_MAX); a file listing more is read
   up to that many. Unreachable in practice: every entry is at least KEY_PATH_LEN bytes. *)
#define VAULTS_MAX 67108863
typedef VaultCnt = [c:nat | c <= VAULTS_MAX] int(c)

(* The vaults into paths/names, their [offset, length] records into meta; how many there are. *)
fun conf_vaults{n:nat}(
    b: !BufN(n),
    paths: &Buf >> Buf,
    names: &Buf >> Buf,
    meta: &Buf >> Buf
):<1> VaultCnt
(* The session directory name of vault (v_0 when it is not listed) appended to dst. *)
fun conf_vault_dir_name{n:nat}(b: !BufN(n), vault: string, dst: &Buf >> Buf):<1> void
(* vaults.json with vault active and listed (appended when it is new); None_vt for a
   broken vault table (logged), which is then not rewritten. *)
fun conf_vaults_json{n:nat}(b: !BufN(n), vault: string):<1> Option_vt(Buf)

(* ---- keybindings.json ------------------------------------------------------- *)

(* Applies the bindings of b over km ("unbind" removes one). A binding whose key or
   command cannot be read is recorded in rj (kind config.keybinding) and skipped. *)
fun conf_keybindings_apply{n:nat}(
    b: !BufN(n),
    km: &Keymap >> Keymap,
    rj: &ConfRejectList >> ConfRejectList
):<1> void

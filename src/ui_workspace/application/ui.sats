staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "win/win.sats"
staload "os/wake.sats"
staload "foundation/pixel.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "flag.sats"
staload "win/input.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/tree/ui_tree.sats"

absviewtype App = ptr

fun app_open(pf: !Ingress | vault: string): App
fun app_free(pf: !Ingress | a: App): void
(* The frame's time is read through ingress (pf); its background work is a quota per draw pass. *)
fun app_draw(pf: !Ingress | a: !App, f: !Font, r: !Rend, w: PxPos, h: PxPos): void
(* The renderer has none of its textures any more (gfx/present.sats). *)
fun app_textures_gone(a: !App, f: !Font): void
fun app_work_pending(pf: !Ingress | a: !App): bool
(* Milliseconds the loop may sleep: 0 when a repaint is due, ~1 when no deadline is armed (wait for input). *)
fun app_idle_wait(pf: !Ingress | a: !App): [r:int | r >= ~1] int(r)
(* One delivered event from ingress_next_event (consumed; the loop dropped a rejected one); w and h are the window size before it. *)
fun app_event(
    pf: !Ingress | a: !App,
    p: !Plat,
    f: !Font,
    r: !Rend,
    ev: DeliveredEvent,
    w: PxPos,
    h: PxPos
): void

(* ---- Keys: the state transition without the platform ----------------------------------

   app_event hands a key to app_key, which changes the application state without the X
   platform (Plat) and the renderer (Rend); what the key asks of them comes back as a
   KeyEffects record and app_event carries it out. Tests drive the same entry with no display. *)

(* What a key leaves to the shell. own_selection: this program now owns CLIPBOARD and PRIMARY
   (a copy or a cut filled the clip buffer, which answers other clients). request_paste: ask for
   the CLIPBOARD text; it arrives as EvPaste and goes to app_paste. vertical: a caret or selection
   move up / down (CMD_CARET_UP/DOWN, CMD_SELECT_UP/DOWN) in tab vertical_tab, which needs the
   renderer's visual rows; CMD_NONE when the key asked for none (vertical_tab is then 0). *)
typedef KeyEffects = @{
    own_selection = Toggle,
    request_paste = Toggle,
    vertical = Cmd,
    vertical_tab = TabIx
}

(* One key press and the text it typed (empty for a key that typed nothing; both borrowed):
   the merge window, the settings window, the vault path field, a prompt, the search query or
   the edited note takes it, as the focus says. *)
fun app_key{n:nat}(pf: !Ingress | a: !App, f: !Font, k: !KeyPress, text: !BufN(n)): KeyEffects
(* The selection text a paste asked for (EvPaste, consumed): inserted only while a paste waits,
   into the line editor that asked for it (prompt, vault path or query), else into the note. *)
fun app_paste{c:nat}(pf: !Ingress | a: !App, b: BufN(c)): void
(* The file tree's Rename for a row, as its context menu does it after a right click on the
   row of the listed tree: the files sidebar shows, the tree is listed when it changed, the
   row is selected and the rename field opens with the row's name, caret after it. *)
fun app_tree_rename_begin(pf: !Ingress | a: !App, row: TreeSource): void

(* ---- The pointer: the state transition without the platform -------------------------

   app_event hands a button press to app_press, a release to app_release, a wheel notch to
   app_wheel and a motion to app_motion; none of them takes the X platform (Plat) or the
   renderer (Rend). What needs the renderer's measures (text widths through font_width, the
   visual rows of a note, a dialog's geometry) is the rest the entry names: app_event runs it
   with the renderer right after, in the order the press or the motion had it, and carries out
   what that rest asks of the platform (a context menu's Cut, Copy or Paste owns the selection
   or asks for the clipboard). Tests drive the same entries with no display. *)

(* Where a press goes on with the renderer. PressDone: nothing is left (the sidebar's divider,
   a press on the rename field's own row). PressDialog: the merge, settings or vault window is
   open; its geometry is measured, so the whole press is left. PressMenu: a press while a context
   menu is open (a submenu is placed at its measured width). PressTabs: the top bar or the
   editor; the top bar's buttons are done, the tab bar's and the editor's hit tests measure
   text. PressSidebar: the sidebar's own part is done (a tree row, a search result, a scroll bar,
   the explorer's new note / folder button); the document top it refreshes is measured, and a
   right press opens the tree's menu at its measured width. PressSidebarSort: as PressSidebar,
   and the explorer's sort button opens its menu at its measured width. For every rest but
   PressDone the line editor's selection is ended by the rest, as the press's last step. *)
datatype PressRest =
    | PressDone
    | PressDialog
    | PressMenu
    | PressTabs
    | PressSidebar
    | PressSidebarSort

(* Where a motion goes on with the renderer. MotionDone: nothing is left. MotionMenu: a context
   menu is open: its hover (a submenu placed at its measured width), then the rest of the motion
   is left. MotionDrag: the hover is done; the drag measures (a tab moved along the tab bar,
   a selection dragged in the editor, a slider or the scroll bar of the settings window). *)
datatype MotionRest =
    | MotionDone
    | MotionMenu
    | MotionDrag

(* A button press (EvButton Pressed) at the window size w, h. *)
fun app_press(pf: !Ingress | a: !App, f: !Font, b: Pointer, w: PxPos, h: PxPos): PressRest
(* A button release (EvButton Released): the drag it ends is dropped (a tab, a file, the
   divider, a scroll bar), the pressed point forgotten. *)
fun app_release(pf: !Ingress | a: !App, b: Pointer, w: PxPos): void
(* A wheel notch (EvWheel) at the window height h: the merge or settings window, a tab strip that
   overflows (one tab per notch), the search results, the file tree or the note under the pointer
   scrolls; Ctrl over the note changes its font size, as the key map says. *)
fun app_wheel(pf: !Ingress | a: !App, b: Pointer, h: PxPos): void
(* A pointer motion (EvMotion) at the window width w: the hover point, the pane under it, and
   the drag a press began (a tab or a file leaving its place, the divider, a scroll bar). *)
fun app_motion(pf: !Ingress | a: !App, m: Spot, w: PxPos): MotionRest

(* A text of the application state, for checks: the prompt field (rename, new file / folder,
   vault path), the search query, the clip buffer, or the edited note's text (the tab that
   takes the keys; empty when the tab has no path). *)
datatype AppText =
    | AppTextPrompt
    | AppTextQuery
    | AppTextClip
    | AppTextNote

(* Replaces out with the text. *)
fun app_text(a: !App, which: AppText, out: &Buf >> Buf): void

(* A view of the application state, for checks: the tab the left pane shows, the selected row
   of the file tree (~1 none), the tree's first shown row, the sidebar's width (0 when no
   sidebar shows) and the note font size, in pixels; where the tree draws: the top of its
   first row and the row height, in pixels; and the first tab in view of the left (or
   only) tab strip. *)
typedef AppView = @{
    active_tab = TabIx,
    tree_selection = TreeSource,
    tree_scroll = TreeRows,
    sidebar_width = PxNat,
    doc_font_px = FontPx,
    tree_top = PxSumPos,
    tree_row_height = PxPos,
    tab_first = Nat
}

fun app_view(a: !App): AppView
(* A motion that changes what is drawn (hover zones, drags); false for any other event. *)
(* Before a frame, on a system whose keyboard has to be shown the text around the caret (win/win.sats plat_shows_field):
   shows it what changed. *)
fun app_field_show(a: !App, p: !Plat): void
fun app_motion_changes(a: !App, ev: !DeliveredEvent): bool
(* 1 when every application selftest passed, 0 otherwise. *)
(* The changes other programs made since the last call (watched with inotify): the tree is
   listed again, clean tabs are read again and conflicting ones ask for the merge. true
   when there were any. *)
fun app_external_poll(pf: !Ingress | a: !App): bool
(* Has news when there are such changes. *)
fun app_watch_wake(a: !App): Wake
(* The settings' frame trace switch (ANTHRACITE_TRACE_FRAMES overrides it). *)
fun app_trace_frames(a: !App): bool
fun app_selftest(pf: !Ingress | r: !Rend, fixture_root: string): [r:nat | r <= 1] int(r)

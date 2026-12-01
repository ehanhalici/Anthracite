staload "mem.sats"
staload "effect/need.sats"
staload "ingress/ingress.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "data_font/resources/font.sats"
staload "flag.sats"
staload "core_platform/input.sats"
staload "ui_workspace/commands/ui_cmd.sats"

absviewtype App = ptr

fun app_open(pf: !Ingress | vault: string): App
fun app_free(pf: !Ingress | a: App): void
(* The frame's time and its work budgets' clock are read through ingress (pf). *)
fun app_draw(pf: !Ingress | a: !App, f: !Font, r: !Rend, w: int, h: int): void
fun app_work_pending(pf: !Ingress | a: !App): bool
(* Milliseconds the loop may sleep: 0 when a repaint is due, ~1 when no deadline is armed (wait for input). *)
fun app_idle_wait(pf: !Ingress | a: !App): [r:int | r >= ~1] int(r)
(* One typed event from ingress_next_event (consumed); w and h are the window size before it. *)
fun app_event(pf: !Ingress | a: !App, p: !Plat, f: !Font, r: !Rend, ev: Event, w: int, h: int): void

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
    vertical_tab = int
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
fun app_tree_rename_begin(pf: !Ingress | a: !App, row: int): void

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
(* A motion that changes what is drawn (hover zones, drags); false for any other event. *)
fun app_motion_changes(a: !App, ev: !Event): bool
(* 1 when every application selftest passed, 0 otherwise. *)
(* The changes other programs made since the last call (watched with inotify): the tree is
   listed again, clean tabs are read again and conflicting ones ask for the merge. true
   when there were any. *)
fun app_external_poll(pf: !Ingress | a: !App): bool
(* The descriptor that becomes readable when there are changes (~1 none). *)
fun app_watch_fd(a: !App): [r:int | r >= ~1] int(r)
(* The settings' frame trace switch (ANTHRACITE_TRACE_FRAMES overrides it). *)
fun app_trace_frames(a: !App): bool
fun app_selftest(pf: !Ingress | r: !Rend, fixture_root: string): [r:nat | r <= 1] int(r)

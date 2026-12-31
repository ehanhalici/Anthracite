(* ---- A keyboard outside the program (win/text_field.sats) ---------------------------- *)

(* The tab the caret is in. *)
fun caret_tab(s: &App_record): TabIx =
    if is_on(s.split) andalso s.cursor_pane = 1 then
        s.righti
    else
        s.active

(* What the keys go to, as on_key has it. The window that chooses a vault has a line to type in where the system has none
   to choose a folder with. *)
fun text_focus(s: &App_record): FieldKind =
    case+ app_modal(s) of
    | ModalMerge() => FieldNone()
    | ModalSettings() => FieldNone()
    | ModalVault() =>
        if ingress_has_folder_dialog() then
            FieldNone()
        else
            FieldLine()
    | ModalNone() =>
        if not(is_prompt_none(s.prompt)) then
            FieldLine()
        else if is_on(s.qfocus) then
            FieldLine()
        else if is_view_read(s.viewmode) then
            FieldNone()
        else if is_off(s.editor_focused) then
            FieldNone()
        else if tabs_len(s.tabs) = 0 then
            FieldNone()
        else
            FieldNote()

(* ---- What it is shown ---- *)

fun line_field(line: !Buf, sel: LineSelection, dst: &Buf >> _): FieldPlace = let
    val () = buffer_clear(dst)
    val () = buffer_append_all(dst, line)
in
    @{at = 0, anchor = edit_line_mark(line, sel), caret = edit_line_caret(line, sel)}
end

fun focus_field(s: &App_record, kind: FieldKind, at: Nat, len: Nat, dst: &Buf >> _): FieldPlace =
    case+ kind of
    | FieldNone() => let
            val () = buffer_clear(dst)
        in
            field_place_none()
        end
    | FieldLine() =>
        if line_prompt_has_keys(s) then
            line_field(s.promptb, s.line_sel, dst)
        else
            line_field(s.query, s.line_sel, dst)
    | FieldNote() => let
            val idx = caret_tab(s)
        in
            tabs_field(s.tabs, idx, at, len, dst)
        end

fun field_holds(field: &TextField, kind: FieldKind, place: FieldPlace, text: !Buf): bool = let
    val () = buf_index_borrow(text)
    val same = field_is_shown(field, kind, place, text)
    val () = buf_unindex_borrow(text)
in
    same
end

(* The window around the caret, so that the next edits need no other. *)
fun field_show_anew(s: &App_record >> _, p: !Plat, kind: FieldKind): void = let
    var text: Buf = buf_make(64)
    val place = focus_field(s, kind, 0, 0, text)
    val () = field_shown(s.field, kind, place, text)
in
    plat_field(p, s.field)
end

(* What the keyboard was shown is shown anew only when it is not what is there: its own edits are in what it has
   (field_edited), and an answer to each would come into the word it writes. *)
fun field_show(s: &App_record >> _, p: !Plat): void = let
    val kind = text_focus(s)
    var text: Buf = buf_make(64)
    val at = s.field.at
    val len = buf_len(s.field.text)
    val place = focus_field(s, kind, at, len, text)
    val same = field_holds(s.field, kind, place, text)
    val () = buf_free(text)
in
    if same then () else field_show_anew(s, p, kind)
end

implement app_field_show(a, p) =
    case+ a of
    | @APP(s) => let
            val () = field_show(s, p)
            val up = s.field_up
            val () = s.field_up := Off
            val () = if is_on(up) then plat_keyboard_up(p) else ()
        in
            fold@(a)
        end

(* A press where a text can be typed brings the keyboard up; one that opens a link or ticks a task does not. *)
fun field_pressed(a: !App, b: Pointer): void =
    case+ a of
    | @APP(s) => let
            val on_text = (
                case+ text_focus(s) of
                | FieldNone() => false
                | FieldLine() => true
                | FieldNote() =>
                    if not(is_zone_editor(s.press_hit.zone)) then
                        false
                    else if is_on(s.click_opens) then
                        false
                    else (
                        case+ s.press_on.what of
                        | PointTask() => false
                        | PointNothing() => true
                        | PointEmbed() => true
                        | PointLink() => true
                        | PointImage() => true
                    )
            ): bool
            val () =
                if on_text andalso is_btn(b.btn, BtnLeft) then
                    s.field_up := On
                else
                    ()
        in
            fold@(a)
        end

(* The window has another size, as when the keyboard came up: the caret stays in sight. *)
fun field_resized(a: !App): void =
    case+ a of
    | @APP(s) => let
            val () = (
                case+ text_focus(s) of
                | FieldNone() => ()
                | FieldLine() => ()
                | FieldNote() => let
                        val idx = caret_tab(s)
                        val ts = s.tabs
                        val () = s.tabs := TNil()
                        val none = s.tabs
                        val () = s.tabs := tabs_follow(ts, idx)
                    in
                        pending_work_publish(tabs_free(none))
                    end
            ): void
        in
            fold@(a)
        end

(* ---- What it does ---- *)

fun note_field_edit(pf: !Ingress | s: &App_record >> _, edit: FieldEdit, text: !Buf): void = let
    val changes = buf_len(text) > 0 orelse edit.start < edit.finish
    val idx = caret_tab(s)
    val () = cache_clear_embed_selection(s.cache)
    val () =
        if changes then
            app_fsm_step(s, ActTypeKey())
        else
            ()
    val ts = s.tabs
    val () = s.tabs := TNil()
    val none = s.tabs
    val ts2 = tabs_field_edit(ts, idx, edit, text)
    val () =
        if changes then
            app_tabs_sync(pf | ts2, idx)
        else
            ()
    val () = s.tabs := ts2
in
    pending_work_publish(tabs_free(none))
end

fun line_field_edit(pf: !Ingress | s: &App_record >> _, edit: FieldEdit, text: !Buf): void =
    if line_prompt_has_keys(s) then let
        (* a prompt reads its text at Enter *)
        val _ = edit_line_field(s.promptb, s.line_sel, edit, text)
    in
    end else let
        val changed = edit_line_field(s.query, s.line_sel, edit, text)
    in
        search_query_edit(pf | s, changed)
    end

fun focus_edit(pf: !Ingress | s: &App_record >> _, edit: FieldEdit, text: !Buf): void =
    case+ s.field.kind of
    | FieldNone() => ()
    | FieldNote() => note_field_edit(pf | s, edit, text)
    | FieldLine() => line_field_edit(pf | s, edit, text)

(* A place past the longest text there can be is past the end of every text, and read as that end. *)
fun place_from(at: Nat, p: Sz): Sz =
    if at <= SZ_MAX_VALUE - p then
        at + p
    else
        SZ_MAX_VALUE

(* The edit in the text the window is of. *)
fun edit_from(at: Sz, edit: FieldEdit): FieldEdit =
    @{
        turn = edit.turn,
        start = place_from(at, edit.start),
        finish = place_from(at, edit.finish),
        anchor = place_from(at, edit.anchor),
        caret = place_from(at, edit.caret)
    }

datatype EditDone =
    | EditDone
    (* it is the Enter key: the place it goes to is selected, and the key does the rest *)
    | EditIsEnter

fun is_line_break_alone(text: !Buf): bool =
    if buf_len(text) = 1 then
        buf_byte_is(text, 0, 10)
    else
        false

(* The edit the Enter key begins with: what it takes the place of is selected. *)
fun edit_selecting(edit: FieldEdit): FieldEdit =
    @{
        turn = edit.turn,
        start = edit.start,
        finish = edit.start,
        anchor = edit.start,
        caret = edit.finish
    }

(* So much is selected that the keyboard was shown nothing (win/text_field.sats): the edit goes where the selection is. *)
fun edit_of_selection(s: &App_record, edit: FieldEdit): FieldEdit =
    case+ s.field.kind of
    | FieldNone() => edit
    | FieldLine() => edit
    | FieldNote() => let
            val idx = caret_tab(s)
            val caret = tabs_caret(s.tabs, idx)
            val anchor = tabs_anchor(s.tabs, idx)
            val lo = min(caret, anchor)
            val hi = max(caret, anchor)
        in
            if hi - lo > FIELD_REACH then
                @{
                    turn = edit.turn,
                    start = place_from(lo, 0),
                    finish = place_from(hi, 0),
                    anchor = edit.anchor,
                    caret = edit.caret
                }
            else
                edit
        end

fun field_text_changed(field: &TextField >> _, edit: FieldEdit, text: !Buf): EditAnswer = let
    val () = buf_index_borrow(text)
    val answer = field_edited(field, edit, text)
    val () = buf_unindex_borrow(text)
in
    answer
end

fun field_edit(pf: !Ingress | s: &App_record >> _, edit: FieldEdit, text: !Buf): EditDone =
    case+ field_text_changed(s.field, edit, text) of
    | EditStale() => EditDone()
    | EditNonsense() => let
            val () = println!("event=field_edit status=rejected reason=no_place")
        in
            EditDone()
        end
    | EditTaken() => let
            val whole = edit_of_selection(s, edit_from(s.field.at, edit))
        in
            if is_line_break_alone(text) then let
                val none = buf_make(1)
                val () = focus_edit(pf | s, edit_selecting(whole), none)
                val () = buf_free(none)
            in
                EditIsEnter()
            end else let
                val () = focus_edit(pf | s, whole, text)
            in
                EditDone()
            end
        end

fun app_field_edit(pf: !Ingress | a: !App, edit: FieldEdit, text: Buf): EditDone =
    case+ a of
    | @APP(s) => let
            val done = field_edit(pf | s, edit, text)
            val () = buf_free(text)
        in
            fold@(a);
            done
        end

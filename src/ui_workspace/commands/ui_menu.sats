staload "win/text_field.sats"
staload "mem.sats"
staload "ui_workspace/common/ui_common.sats"
staload "win/input.sats"
staload "ui_workspace/commands/ui_keymap.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "foundation/arith.sats"
staload "foundation/pixel.sats"

(* What Left and Right mean on a line: the text's order, where the caret is drawn by the width of
   the text before it, or the way they point, where it is drawn at its glyph (step_on_screen). *)
datatype LineArrows =
    | ArrowsByText
    | ArrowsOnScreen

(* One key press on a line editor (prompt, query, vault path): text is what it typed (after
   the ingress text filter), empty for a key that typed nothing; sel is the editor's caret and
   selection; km is the note's keymap. Caret motions (character, word, start / end), selecting
   with them, and the delete keys (character, word) are the note's commands under the note's
   rules (caret_step.sats, cmd_caret_motion / cmd_caret_cut); the start and end of the line are
   those of the text. Up / Down end a selection where the caret is; Return answers EditSubmit and
   Escape EditCancel. Typing and a paste go in at the caret in place of the selection. Select all,
   copy and cut are commands too (EditCopied / EditCut, nothing without a selection); paste
   answers EditPaste. Moving the caret answers EditNone. *)
fun edit_line{n:nat}(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    clip: &Buf >> Buf,
    km: !Keymap,
    arrows: LineArrows,
    k: !KeyPress,
    text: !BufN(n)
):<1> EditResult
(* The clipboard text a paste brought, put in at the caret in place of the selection (the caret
   ends after it). A line holds one line:
   leading and trailing line breaks are dropped, each inner one (CR, LF or CR LF) becomes a
   space, other control bytes are dropped. EditNone when nothing is left to insert. *)
fun edit_line_paste{n:nat}(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    pasted: !BufN(n)
):<1> EditResult
(* What a keyboard outside the program did (win/text_field.sats): the bytes [start, finish) become text, cleaned as a
   paste is, and the selection goes from anchor to caret. EditNone when the text stays. *)
fun edit_line_field(
    b: &Buf >> Buf,
    sel: &LineSelection >> _,
    edit: FieldEdit,
    text: !Buf
):<1> EditResult
(* The caret at the end of the text, nothing selected: a field that just took the keys. *)
fun line_selection_end(b: !Buf):<> LineSelection
(* The caret and the other end of the selection within the text (ui_line_edit_draw's cursor and
   mark): an offset beyond the text reads as its end. *)
fun edit_line_caret(b: !Buf, sel: LineSelection):<> Sz
fun edit_line_mark(b: !Buf, sel: LineSelection):<> Sz

datatype TextItem =
      TextCut
    | TextCopy
    | TextPaste
    | TextClear

datatype ImageItem =
      ImageCopy
    | ImageReveal
    | ImageDelete

datatype TreeItem =
      TreeNewFile
    | TreeNewFolder
    | TreeRename
    | TreeDelete

(* A menu and a submenu carry the number of their rows, so a row number belongs to its own menu:
   every function of a row takes one below that number. *)
stadef MENU_ROWS_MAX = 10

datatype MenuVariantOf(int) =
    | MenuVarEditText(10)
    | MenuVarImage(3)
    | MenuVarReadText(2)
    | MenuVarTreeItem(5)
    | MenuVarTreeEmpty(2)
    | MenuVarSort(6)
    (* only in a narrow window: what the bars' buttons for the note and for the program open *)
    | MenuVarNote(3)
    | MenuVarProgram(3)

(* A row of a menu is as tall as a mouse needs, or as a finger does. *)
datatype MenuRows =
      RowsForMouse
    | RowsForFinger

typedef MenuVariant = [n:pos | n <= MENU_ROWS_MAX] MenuVariantOf(n)

datatype SubmenuOf(int) =
    | SubNone(0)
    | SubFormat(4)
    | SubParagraph(9)
    | SubInsert(6)

typedef SubmenuL1 = [n:nat | n < MENU_ROWS_MAX] SubmenuOf(n)

(* A row of a menu of n rows, or ~1 for none. *)
typedef MenuRowHit(n:int) = [r:int | ~1 <= r; r < n] int(r)

(* Context menu actions, grouped by what they change so every dispatch is an
   exhaustive case+ without a wildcard arm. *)
datatype WrapEdit =
    | WrapWikiLink
    | WrapExtLink
    | WrapBold
    | WrapItalic
    | WrapStrike
    | WrapHighlight
    | WrapFootnote
    | WrapCodeBlock
    | WrapMathBlock

datatype PrefixEdit =
    | PrefixBulletList
    | PrefixNumberList
    | PrefixTaskList
    | PrefixHeading1
    | PrefixHeading2
    | PrefixHeading3
    | PrefixHeading4
    | PrefixHeading5
    | PrefixHeading6

datatype InsertEdit =
      InsertTable
    | InsertCallout
    | InsertHr

datatype ClipAction =
    | ClipCut
    | ClipCopy
    | ClipPaste
    | ClipPastePlain
    | ClipSelectAll
    | ClipImgCopy
    | ClipImgReveal
    | ClipImgRemove

datatype TreeAction =
      TreeActNewNote
    | TreeActNewDir
    | TreeActDuplicate
    | TreeActRename
    | TreeActDelete

(* What a wide window has a button for. *)
datatype ShellAction =
    | ShellMode
    | ShellFind
    | ShellCloseNote
    | ShellFiles
    | ShellVault
    | ShellSettings

(* Linear: the payload constructors are boxed, and ATS frees a box only when a
   ~pattern consumes it (no GC). The nullary groups above are unboxed. *)
datavtype ContextAction =
    | CtxNone
    | CtxWrap of WrapEdit
    | CtxPrefix of PrefixEdit
    | CtxInsert of InsertEdit
    | CtxClip of ClipAction
    | CtxTree of TreeAction
    | CtxSort of TreeSort
    | CtxShell of ShellAction

(* Total, injective numbering of ContextAction (equality and tests): 0 none, 100+ wrap, 200+ prefix,
   300+ insert, 400+ clip, 500+ tree, 600+ sort, 700+ shell. *)
fun context_action_code(a: !ContextAction):<> [r:nat | r <= 705] int(r)
fun context_action_free(a: ContextAction):<> void
fun sub_menu_code(s: SubmenuL1):<> [r:nat | r <= 3] int(r)

fun tree_row(t: TreeItem):<> [r:nat | r <= 3] int(r)

fun is_sub_none(s: SubmenuL1):<1> bool
fun sub_menu_eq(a: SubmenuL1, b: SubmenuL1):<1> bool
fun menu_var_count{n:int}(mv: MenuVariantOf(n)):<> [0 < n; n <= MENU_ROWS_MAX] int(n)
fun menu_sub_count{n:int}(sub: SubmenuOf(n)):<> [0 <= n; n < MENU_ROWS_MAX] int(n)
(* Pixel offset of row idx from the menu top (separators included); the count itself is the offset
   of the bottom. *)
fun menu_var_row_y{n,i:nat | i <= n; n <= MENU_ROWS_MAX}(
    mv: MenuVariantOf(n),
    idx: int(i),
    rows: MenuRows
):<1> [y:nat | y <= 506] int(y)
fun menu_sub_row_y{n,i:nat | i <= n; n <= MENU_ROWS_MAX}(
    sub: SubmenuOf(n),
    idx: int(i),
    rows: MenuRows
):<1> [y:nat | y <= 506] int(y)
fun menu_row_h(rows: MenuRows):<> [h:int | h == 34 || h == 48] int(h)

(* The box of the new file's and the new folder's name, taller for a finger. *)
typedef PromptBox = @{
    x = natLte(64),
    y = natLte(128),
    w = [w:nat | w >= 128; w <= 512] int(w),
    h = natLte(128),
    (* the field's top in the box, and its height *)
    field_y = natLte(64),
    field_h = [h:nat | h >= 26; h <= 64] int(h)
}

fun prompt_box(rows: MenuRows):<> PromptBox
fun draw_prompt(
    f: !Font,
    r: !Rend,
    b: !Buf,
    sel: LineSelection,
    prompt: PromptKind,
    rows: MenuRows
):<1> void

fun menu_var_height(mv: MenuVariant, rows: MenuRows):<1> [h:nat | h <= 514] int(h)
fun menu_sub_height(sub: SubmenuL1, rows: MenuRows):<1> [h:nat | h <= 514] int(h)
(* CtxNone for a row that opens a submenu. *)
fun menu_var_action{n:int}{i:nat | i < n}(mv: MenuVariantOf(n), idx: int(i)):<1> ContextAction
fun menu_sub_action{n:int}{i:nat | i < n}(sub: SubmenuOf(n), idx: int(i)):<1> ContextAction
fun menu_var_submenu{n:int}{i:nat | i < n}(mv: MenuVariantOf(n), idx: int(i)):<1> SubmenuL1
fun menu_var_label{n:int}{i:nat | i < n}(mv: MenuVariantOf(n), idx: int(i)):<1> string
fun menu_sub_label{n:int}{i:nat | i < n}(sub: SubmenuOf(n), idx: int(i)):<1> string
(* The root row that opens sub, or ~1 when no row of mv opens it. *)
fun menu_var_row_for_sub{n:int}(mv: MenuVariantOf(n), sub: SubmenuL1):<> MenuRowHit(n)
fun menu_var_measure_width(f: !Font, r: !Rend, mv: MenuVariant):<1> PxSumNat
fun menu_sub_measure_width(f: !Font, r: !Rend, sub: SubmenuL1):<1> PxSumNat
(* The root row under (x, y), or ~1 when the point is outside the menu rows. *)
fun menu_hit_root{n:int}(
    mv: MenuVariantOf(n),
    mx: Px,
    my: PxSum,
    mw: PxSumNat,
    x: Px,
    y: PxSum,
    rows: MenuRows
):<1> MenuRowHit(n)
(* The submenu row under (x, y), or ~1 when the point is outside the submenu rows. *)
fun menu_hit_sub{n:int}(
    sub: SubmenuOf(n),
    sx: Px,
    sy: PxSum,
    sw: PxSumNat,
    x: Px,
    y: PxSum,
    rows: MenuRows
):<1> MenuRowHit(n)
(* The submenu beside the root menu, kept inside a window of w by h like the root menu. *)
fun menu_sub_pos(
    mv: MenuVariant,
    sub: SubmenuL1,
    mx: Px,
    my: PxSum,
    mw: PxSumNat,
    sub_w: PxSumNat,
    w: PxPos,
    h: PxSumPos,
    sx: &Px >> Px,
    sy: &PxSum >> PxSum,
    sw: &PxSumNat >> PxSumNat,
    rows: MenuRows
):<1> void
(* A root menu of width mw kept inside a window of w by h (h a page height, see last_h): x at most
   PX_MAX, y at most the height. *)
fun menu_clamp_root(
    mv: MenuVariant,
    mx: &Px >> Px,
    my: &PxSum >> PxSum,
    mw: PxSumNat,
    w: PxPos,
    h: PxSumPos,
    rows: MenuRows
):<1> void
(* A root menu's width in a window of width w: the measured width, at most w - 8 (and 40). *)
fun menu_fit_width(w: PxPos, measured: PxSumNat):<> PxSumNat
fun menu_compute_width(f: !Font, r: !Rend):<1> PxSumNat
(* checked: the root row carrying the check mark (the sort menu's current order), ~1 none. *)
fun draw_menu_v2{n:int}(
    f: !Font,
    r: !Rend,
    mv: MenuVariantOf(n),
    sub: SubmenuL1,
    mx: Px,
    my: PxSum,
    mw: PxSumNat,
    sx: Px,
    sy: PxSum,
    sw: PxSumNat,
    hx: Px,
    hy: PxSum,
    checked: MenuRowHit(n),
    rows: MenuRows
):<1> void

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "airlock.sats"
staload "flag.sats"
staload "os/cstr.sats"
staload "core_platform/input.sats"
staload "core_platform/platform.sats"
staload "core_render/render.sats"
staload "core_render/gl.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text_draw.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/commands/ui_menu.sats"

implement text_row(t) =
    case+ t of
    | TextCut() => 0
    | TextCopy() => 1
    | TextPaste() => 2
    | TextClear() => 3

implement image_row(t) =
    case+ t of
    | ImageCopy() => 0
    | ImageReveal() => 1
    | ImageDelete() => 2

implement tree_row(t) =
    case+ t of
    | TreeNewFile() => 0
    | TreeNewFolder() => 1
    | TreeRename() => 2
    | TreeDelete() => 3

staload "ui_workspace/widgets/ui_widgets.sats"

fun menu_item_y(base_y: int, idx: int): int = iadd(base_y, imul(idx, UI_MENU_ITEM_HEIGHT))

fun draw_menu_text_items(f: !Font, r: !Rend, menux: int, menuy: int, mw: int): void = let
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextCut)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Kes",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextCopy)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Kopyala",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextPaste)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yapıştır",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, text_row(TextClear)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Biçimlendirmeyi Temizle",
        Off
    )
in
end

fun draw_menu_image_items(f: !Font, r: !Rend, menux: int, menuy: int, mw: int): void = let
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, image_row(ImageCopy)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Görseli Kopyala",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, image_row(ImageReveal)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Dosya Konumunu Aç",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, image_row(ImageDelete)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Dokümandan Kaldır",
        Off
    )
in
end

fun draw_menu_tree_items(f: !Font, r: !Rend, menux: int, menuy: int, mw: int): void = let
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeNewFile)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yeni Dosya Oluştur",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeNewFolder)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yeni Klasör Oluştur",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeRename)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Yeniden Adlandır",
        Off
    )
    val () = ui_hover_label(
        f,
        r,
        menux,
        menu_item_y(menuy, tree_row(TreeDelete)),
        mw,
        UI_MENU_ITEM_HEIGHT,
        "Sil",
        Off
    )
in
end

implement draw_menu(f, r, menu, menux, menuy, menuw) = let
    val n =
        if is_menu_text(menu) then
            4
        else if is_menu_image(menu) then
            3
        else if is_menu_filetree(menu) then
            4
        else
            0
    val mw = if igt(menuw, 0) then menuw else UI_MENU_WIDTH
    val mh = imul(n, UI_MENU_ITEM_HEIGHT)
    val () =
        if igt(n, 0) then
            ui_pane_begin(r, menux, menuy, mw, mh, col_menu_pane())
        else
            ()
in
    if is_menu_text(menu) then
        draw_menu_text_items(f, r, menux, menuy, mw)
    else if is_menu_image(menu) then
        draw_menu_image_items(f, r, menux, menuy, mw)
    else if is_menu_filetree(menu) then
        draw_menu_tree_items(f, r, menux, menuy, mw)
    else
        ()
end

implement sub_menu_code(s) =
    case+ s of
    | SubNone() => 0
    | SubFormat() => 1
    | SubParagraph() => 2
    | SubInsert() => 3

implement is_sub_none(s) = ieq(sub_menu_code(s), 0)

implement sub_menu_eq(a, b) = ieq(sub_menu_code(a), sub_menu_code(b))

(* Codes: 0 none, 100+ wrap, 200+ prefix, 300+ insert, 400+ clip, 500+ tree, 600+ sort. *)
fun wrap_edit_code(e: WrapEdit): [r:nat | r <= 8] int(r) =
    case+ e of
    | WrapWikiLink() => 0
    | WrapExtLink() => 1
    | WrapBold() => 2
    | WrapItalic() => 3
    | WrapStrike() => 4
    | WrapHighlight() => 5
    | WrapFootnote() => 6
    | WrapCodeBlock() => 7
    | WrapMathBlock() => 8

fun prefix_edit_code(e: PrefixEdit): [r:nat | r <= 8] int(r) =
    case+ e of
    | PrefixBulletList() => 0
    | PrefixNumberList() => 1
    | PrefixTaskList() => 2
    | PrefixHeading1() => 3
    | PrefixHeading2() => 4
    | PrefixHeading3() => 5
    | PrefixHeading4() => 6
    | PrefixHeading5() => 7
    | PrefixHeading6() => 8

fun insert_edit_code(e: InsertEdit): [r:nat | r <= 2] int(r) =
    case+ e of
    | InsertTable() => 0
    | InsertCallout() => 1
    | InsertHr() => 2

fun clip_action_code(c: ClipAction): [r:nat | r <= 7] int(r) =
    case+ c of
    | ClipCut() => 0
    | ClipCopy() => 1
    | ClipPaste() => 2
    | ClipPastePlain() => 3
    | ClipSelectAll() => 4
    | ClipImgCopy() => 5
    | ClipImgReveal() => 6
    | ClipImgRemove() => 7

fun tree_action_code(t: TreeAction): [r:nat | r <= 4] int(r) =
    case+ t of
    | TreeActNewNote() => 0
    | TreeActNewDir() => 1
    | TreeActDuplicate() => 2
    | TreeActRename() => 3
    | TreeActDelete() => 4

implement context_action_code(a) =
    case+ a of
    | CtxNone() => 0
    | CtxWrap(w) => 100 + wrap_edit_code(w)
    | CtxPrefix(p) => 200 + prefix_edit_code(p)
    | CtxInsert(i) => 300 + insert_edit_code(i)
    | CtxClip(c) => 400 + clip_action_code(c)
    | CtxTree(t) => 500 + tree_action_code(t)
    | CtxSort(k) => 600 + tree_sort_code(k)

implement context_action_free(a) =
    case+ a of
    | ~CtxNone() => ()
    | ~CtxWrap(_) => ()
    | ~CtxPrefix(_) => ()
    | ~CtxInsert(_) => ()
    | ~CtxClip(_) => ()
    | ~CtxTree(_) => ()
    | ~CtxSort(_) => ()

implement menu_var_count(mv) =
    case+ mv of
    | MenuVarEditText() => 10
    | MenuVarImage() => 3
    | MenuVarReadText() => 2
    | MenuVarTreeItem() => 5
    | MenuVarTreeEmpty() => 2
    | MenuVarSort() => 6

implement menu_sub_count(sub) =
    case+ sub of
    | SubNone() => 0
    | SubFormat() => 4
    | SubParagraph() => 9
    | SubInsert() => 6

fun var_sep_before(mv: MenuVariant, i: int): bool =
    case+ mv of
    | MenuVarEditText() => ieq(i, 2) orelse ieq(i, 5)
    | MenuVarTreeItem() => ieq(i, 4)
    | MenuVarImage() => false
    | MenuVarReadText() => false
    | MenuVarTreeEmpty() => false
    | MenuVarSort() => ieq(i, 2) orelse ieq(i, 4)

fun sub_sep_before(sub: SubmenuL1, i: int): bool =
    case+ sub of
    | SubParagraph() => ieq(i, 3)
    | SubNone() => false
    | SubFormat() => false
    | SubInsert() => false

fun var_sep_count_before(mv: MenuVariant, i: int): [s:nat | s <= 2] int(s) =
    case+ mv of
    | MenuVarEditText() =>
        if ige(i, 5) then
            2
        else if ige(i, 2) then
            1
        else
            0
    | MenuVarTreeItem() => if ige(i, 4) then 1 else 0
    | MenuVarImage() => 0
    | MenuVarReadText() => 0
    | MenuVarTreeEmpty() => 0
    | MenuVarSort() =>
        if ige(i, 4) then
            2
        else if ige(i, 2) then
            1
        else
            0

fun sub_sep_count_before(sub: SubmenuL1, i: int): [s:nat | s <= 1] int(s) =
    case+ sub of
    | SubParagraph() => if ige(i, 3) then 1 else 0
    | SubNone() => 0
    | SubFormat() => 0
    | SubInsert() => 0

implement menu_var_row_y(mv, idx) =
    UI_MENU_PAD_Y + idx * UI_MENU_ITEM_HEIGHT + var_sep_count_before(mv, idx) * UI_MENU_SEP_H

implement menu_sub_row_y(sub, idx) =
    UI_MENU_PAD_Y + idx * UI_MENU_ITEM_HEIGHT + sub_sep_count_before(sub, idx) * UI_MENU_SEP_H

implement menu_var_height(mv) = let
    val n = menu_var_count(mv)
in
    if n > 0 then
        menu_var_row_y(mv, n) + UI_MENU_PAD_Y
    else
        0
end

implement menu_sub_height(sub) = let
    val n = menu_sub_count(sub)
in
    if n > 0 then
        menu_sub_row_y(sub, n) + UI_MENU_PAD_Y
    else
        0
end

fun edit_text_action(i: int): ContextAction =
    if ieq(i, 0) then
        CtxWrap(WrapWikiLink())
    else if ieq(i, 1) then
        CtxWrap(WrapExtLink())
    else if ieq(i, 5) then
        CtxClip(ClipCut())
    else if ieq(i, 6) then
        CtxClip(ClipCopy())
    else if ieq(i, 7) then
        CtxClip(ClipPaste())
    else if ieq(i, 8) then
        CtxClip(ClipPastePlain())
    else if ieq(i, 9) then
        CtxClip(ClipSelectAll())
    else
        CtxNone()

fun tree_item_action(i: int): ContextAction =
    if ieq(i, 0) then
        CtxTree(TreeActNewNote())
    else if ieq(i, 1) then
        CtxTree(TreeActNewDir())
    else if ieq(i, 2) then
        CtxTree(TreeActDuplicate())
    else if ieq(i, 3) then
        CtxTree(TreeActRename())
    else if ieq(i, 4) then
        CtxTree(TreeActDelete())
    else
        CtxNone()

implement menu_var_action(mv, idx) =
    case+ mv of
    | MenuVarEditText() => edit_text_action(idx)
    | MenuVarImage() =>
        if ieq(idx, 0) then
            CtxClip(ClipImgCopy())
        else if ieq(idx, 1) then
            CtxClip(ClipImgReveal())
        else if ieq(idx, 2) then
            CtxClip(ClipImgRemove())
        else
            CtxNone()
    | MenuVarReadText() =>
        if ieq(idx, 0) then
            CtxClip(ClipCopy())
        else if ieq(idx, 1) then
            CtxClip(ClipSelectAll())
        else
            CtxNone()
    | MenuVarTreeItem() => tree_item_action(idx)
    | MenuVarTreeEmpty() =>
        if ieq(idx, 0) then
            CtxTree(TreeActNewNote())
        else if ieq(idx, 1) then
            CtxTree(TreeActNewDir())
        else
            CtxNone()
    | MenuVarSort() =>
        if ige(idx, 0) andalso ile(idx, 5) then
            CtxSort(tree_sort_of_code(idx))
        else
            CtxNone()

fun sub_para_action(i: int): ContextAction =
    if ieq(i, 0) then
        CtxPrefix(PrefixBulletList())
    else if ieq(i, 1) then
        CtxPrefix(PrefixNumberList())
    else if ieq(i, 2) then
        CtxPrefix(PrefixTaskList())
    else if ieq(i, 3) then
        CtxPrefix(PrefixHeading1())
    else if ieq(i, 4) then
        CtxPrefix(PrefixHeading2())
    else if ieq(i, 5) then
        CtxPrefix(PrefixHeading3())
    else if ieq(i, 6) then
        CtxPrefix(PrefixHeading4())
    else if ieq(i, 7) then
        CtxPrefix(PrefixHeading5())
    else if ieq(i, 8) then
        CtxPrefix(PrefixHeading6())
    else
        CtxNone()

fun sub_insert_action(i: int): ContextAction =
    if ieq(i, 0) then
        CtxWrap(WrapFootnote())
    else if ieq(i, 1) then
        CtxInsert(InsertTable())
    else if ieq(i, 2) then
        CtxInsert(InsertCallout())
    else if ieq(i, 3) then
        CtxInsert(InsertHr())
    else if ieq(i, 4) then
        CtxWrap(WrapCodeBlock())
    else if ieq(i, 5) then
        CtxWrap(WrapMathBlock())
    else
        CtxNone()

implement menu_sub_action(sub, idx) =
    case+ sub of
    | SubNone() => CtxNone()
    | SubFormat() =>
        if ieq(idx, 0) then
            CtxWrap(WrapBold())
        else if ieq(idx, 1) then
            CtxWrap(WrapItalic())
        else if ieq(idx, 2) then
            CtxWrap(WrapStrike())
        else if ieq(idx, 3) then
            CtxWrap(WrapHighlight())
        else
            CtxNone()
    | SubParagraph() => sub_para_action(idx)
    | SubInsert() => sub_insert_action(idx)

implement menu_var_submenu(mv, idx) =
    case+ mv of
    | MenuVarEditText() =>
        if ieq(idx, 2) then
            SubFormat
        else if ieq(idx, 3) then
            SubParagraph
        else if ieq(idx, 4) then
            SubInsert
        else
            SubNone
    | MenuVarImage() => SubNone
    | MenuVarReadText() => SubNone
    | MenuVarTreeItem() => SubNone
    | MenuVarTreeEmpty() => SubNone
    | MenuVarSort() => SubNone

fun edit_text_label(i: int): string =
    if ieq(i, 0) then
        "Bağlantı ekle"
    else if ieq(i, 1) then
        "Dış bağlantı ekle"
    else if ieq(i, 2) then
        "Biçimlendirme"
    else if ieq(i, 3) then
        "Paragraf"
    else if ieq(i, 4) then
        "Ekle"
    else if ieq(i, 5) then
        "Kes"
    else if ieq(i, 6) then
        "Kopyala"
    else if ieq(i, 7) then
        "Yapıştır"
    else if ieq(i, 8) then
        "Düz metin olarak yapıştır"
    else
        "Tümünü seç"

fun tree_item_label(i: int): string =
    if ieq(i, 0) then
        "Yeni not"
    else if ieq(i, 1) then
        "Yeni klasör"
    else if ieq(i, 2) then
        "Kopyasını oluştur"
    else if ieq(i, 3) then
        "Yeniden adlandır"
    else
        "Sil"

fun sort_label(i: int): string =
    if ieq(i, 0) then
        "İsme göre sırala (A'dan Z'ye)"
    else if ieq(i, 1) then
        "İsme göre sırala (Z'den A'ya)"
    else if ieq(i, 2) then
        "Değiştirilme zamanına göre sırala (yeniden eskiye)"
    else if ieq(i, 3) then
        "Değiştirilme zamanına göre sırala (eskiden yeniye)"
    else if ieq(i, 4) then
        "Oluşturma tarihi (yeniden eskiye)"
    else
        "Oluşturma tarihi (eskiden yeniye)"

implement menu_var_label(mv, idx) =
    case+ mv of
    | MenuVarEditText() => edit_text_label(idx)
    | MenuVarImage() =>
        if ieq(idx, 0) then
            "Görseli Kopyala"
        else if ieq(idx, 1) then
            "Dosya Konumunu Aç"
        else
            "Dokümandan Kaldır"
    | MenuVarReadText() => if ieq(idx, 0) then "Kopyala" else "Tümünü seç"
    | MenuVarTreeItem() => tree_item_label(idx)
    | MenuVarTreeEmpty() => if ieq(idx, 0) then "Yeni not" else "Yeni klasör"
    | MenuVarSort() => sort_label(idx)

fun sub_para_label(i: int): string =
    if ieq(i, 0) then
        "Madde işaretli liste"
    else if ieq(i, 1) then
        "Numaralı liste"
    else if ieq(i, 2) then
        "[x] İşaretli liste"
    else if ieq(i, 3) then
        "Başlık 1"
    else if ieq(i, 4) then
        "Başlık 2"
    else if ieq(i, 5) then
        "Başlık 3"
    else if ieq(i, 6) then
        "Başlık 4"
    else if ieq(i, 7) then
        "Başlık 5"
    else
        "Başlık 6"

fun sub_insert_label(i: int): string =
    if ieq(i, 0) then
        "Dipnot"
    else if ieq(i, 1) then
        "Tablo"
    else if ieq(i, 2) then
        "Çağrı"
    else if ieq(i, 3) then
        "Yatay çizgi"
    else if ieq(i, 4) then
        "Kod bloğu"
    else
        "Matematik bloğu"

implement menu_sub_label(sub, idx) =
    case+ sub of
    | SubNone() => ""
    | SubFormat() =>
        if ieq(idx, 0) then
            "Kalın"
        else if ieq(idx, 1) then
            "İtalik"
        else if ieq(idx, 2) then
            "Üstü çizgili"
        else
            "Vurgula"
    | SubParagraph() => sub_para_label(idx)
    | SubInsert() => sub_insert_label(idx)

implement menu_var_row_for_sub(mv, sub) =
    case+ mv of
    | MenuVarEditText() => (
            case+ sub of
            | SubFormat() => 2
            | SubParagraph() => 3
            | SubInsert() => 4
            | SubNone() => ~1
        )
    | MenuVarImage() => ~1
    | MenuVarReadText() => ~1
    | MenuVarTreeItem() => ~1
    | MenuVarTreeEmpty() => ~1
    | MenuVarSort() => ~1

fun hit_root_m{rem,i:nat} .<rem>. (
    rem: int(rem),
    mv: MenuVariant,
    my: int,
    i: int(i),
    y: int
): [r:int | r >= ~1; r < i + rem] int(r) =
    if rem = 0 then
        ~1
    else let
        val ry = iadd(my, menu_var_row_y(mv, i))
    in
        if ige(y, ry) andalso ilt(y, iadd(ry, UI_MENU_ITEM_HEIGHT)) then
            i
        else
            hit_root_m(rem - 1, mv, my, i + 1, y)
    end

fun hit_sub_m{rem,i:nat} .<rem>. (
    rem: int(rem),
    sub: SubmenuL1,
    sy: int,
    i: int(i),
    y: int
): [r:int | r >= ~1; r < i + rem] int(r) =
    if rem = 0 then
        ~1
    else let
        val ry = iadd(sy, menu_sub_row_y(sub, i))
    in
        if ige(y, ry) andalso ilt(y, iadd(ry, UI_MENU_ITEM_HEIGHT)) then
            i
        else
            hit_sub_m(rem - 1, sub, sy, i + 1, y)
    end

implement menu_hit_root(mv, mx, my, mw, x, y) = let
    val n = menu_var_count(mv)
in
    if ile(n, 0) orelse ilt(x, mx) orelse ige(x, iadd(mx, mw)) then
        ~1
    else
        hit_root_m(n, mv, my, 0, y)
end

implement menu_hit_sub(sub, sx, sy, sw, x, y) = let
    val n = menu_sub_count(sub)
in
    if ile(n, 0) orelse ilt(x, sx) orelse ige(x, iadd(sx, sw)) then
        ~1
    else
        hit_sub_m(n, sub, sy, 0, y)
end

implement menu_sub_pos(mv, sub, mx, my, mw, sub_w, w, h, sx, sy, sw) = let
    val r_idx = menu_var_row_for_sub(mv, sub)
    val sw_val = imin(imax(40, isub(w, 8)), imax(UI_MENU_SUB_MIN_WIDTH, sub_w))
    val sh = menu_sub_height(sub)
    val right_x = isub(iadd(mx, mw), 4)
    val sx_raw =
        if ile(iadd(right_x, sw_val), isub(w, 4)) then
            right_x
        else
            imax(4, iadd(isub(mx, sw_val), 4))
    val max_sx = imax(4, isub(w, iadd(sw_val, 4)))
    val y_off =
        if r_idx >= 0 then
            isub(menu_var_row_y(mv, r_idx), UI_MENU_PAD_Y)
        else
            0
    val sy_raw = iadd(my, y_off)
    val max_sy = imax(4, isub(h, iadd(sh, 4)))
in
    sx := imax(4, imin(max_sx, sx_raw));
    sy := imax(4, imin(max_sy, sy_raw));
    sw := sw_val
end

implement menu_clamp_root(mv, mx, my, mw, w, h) = let
    val mh = menu_var_height(mv)
    val max_x = imax(4, isub(w, iadd(mw, 4)))
    val max_y = imax(4, isub(h, iadd(mh, 4)))
in
    mx := imax(4, imin(max_x, mx));
    my := imax(4, imin(max_y, my))
end

fun nat_max{a,b:nat}(a: int(a), b: int(b)): [c:nat | c >= a; c >= b] int(c) = if a > b then a else b

fun menu_pad_r(has_sub: bool): [p:nat] int(p) =
    if has_sub then
        UI_MENU_SUB_PAD_R
    else
        UI_MENU_PAD_R

(* Rows of this menu keep room on the right for a check mark. *)
fun var_has_mark(mv: MenuVariant): bool =
    case+ mv of
    | MenuVarSort() => true
    | MenuVarEditText() => false
    | MenuVarImage() => false
    | MenuVarReadText() => false
    | MenuVarTreeItem() => false
    | MenuVarTreeEmpty() => false

fun measure_var_w_m{rem,b:nat} .<rem>. (
    rem: int(rem),
    f: !Font,
    r: !Rend,
    mv: MenuVariant,
    i: int,
    best: int(b)
): [w:nat] int(w) =
    if rem = 0 then
        best
    else let
        val lbl = menu_var_label(mv, i)
        val tw = font_width(f, r, c_str_ptr(lbl), c_strlen(lbl))
        val has_sub = not(is_sub_none(menu_var_submenu(mv, i)))
        val pr = menu_pad_r(has_sub orelse var_has_mark(mv))
        val rw = tw + UI_MENU_PAD_L + pr
    in
        measure_var_w_m(rem - 1, f, r, mv, iadd(i, 1), nat_max(best, rw))
    end

implement menu_var_measure_width(f, r, mv) =
    measure_var_w_m(menu_var_count(mv), f, r, mv, 0, UI_MENU_WIDTH)

fun measure_sub_w_m{rem,b:nat} .<rem>. (
    rem: int(rem),
    f: !Font,
    r: !Rend,
    sub: SubmenuL1,
    i: int,
    best: int(b)
): [w:nat] int(w) =
    if rem = 0 then
        best
    else let
        val lbl = menu_sub_label(sub, i)
        val tw = font_width(f, r, c_str_ptr(lbl), c_strlen(lbl))
        val rw = tw + UI_MENU_PAD_L + UI_MENU_PAD_R
    in
        measure_sub_w_m(rem - 1, f, r, sub, iadd(i, 1), nat_max(best, rw))
    end

implement menu_sub_measure_width(f, r, sub) =
    measure_sub_w_m(menu_sub_count(sub), f, r, sub, 0, UI_MENU_SUB_MIN_WIDTH)

implement menu_compute_width(f, r) = let
    val r1 = nat_max(
        menu_var_measure_width(f, r, MenuVarEditText),
        menu_var_measure_width(f, r, MenuVarImage)
    )
    val r2 = nat_max(r1, menu_var_measure_width(f, r, MenuVarTreeItem))
    val s1 =
        nat_max(menu_sub_measure_width(f, r, SubFormat), menu_sub_measure_width(f, r, SubParagraph))
in
    nat_max(r2, nat_max(s1, menu_sub_measure_width(f, r, SubInsert)))
end

fun draw_menu_row(
    f: !Font,
    r: !Rend,
    px: int,
    iy: int,
    pw: int,
    label: string,
    has_sep: bool,
    is_hov: bool,
    has_sub: bool,
    is_danger: bool
): void = let
    val () =
        if has_sep then
            ui_divider(r, iadd(px, 10), isub(iy, 5), imax(1, isub(pw, 20)), Horizontal)
        else
            ()
    val pill_col =
        if is_danger then
            col_danger_soft()
        else
            col_accent_soft()
    val () =
        if is_hov then
            rend_rrect(
                r,
                iadd(px, 6),
                iadd(iy, 2),
                imax(1, isub(pw, 12)),
                isub(UI_MENU_ITEM_HEIGHT, 4),
                6,
                pill_col
            )
        else
            ()
    val tc =
        if is_danger then
            col_danger()
        else if is_hov then
            col_white()
        else
            col_text()
    val pad_r =
        if has_sub then
            UI_MENU_SUB_PAD_R
        else
            UI_MENU_PAD_R
    val () = ui_draw_fitted_text(
        f,
        r,
        px,
        iy,
        pw,
        UI_MENU_ITEM_HEIGHT,
        UI_MENU_PAD_L,
        pad_r,
        Off,
        label,
        tc
    )
in
    if has_sub then
        ui_draw_icon(
            f,
            r,
            UI_ICON_CHEVRON_RIGHT,
            isub(iadd(px, pw), 20),
            iadd(iy, idiv(isub(UI_MENU_ITEM_HEIGHT, 8), 2)),
            8,
            if is_hov then col_white() else col_muted()
        )
    else
        ()
end

fun var_is_danger(mv: MenuVariant, i: int): bool =
    case+ mv of
    | MenuVarTreeItem() => ieq(i, 4)
    | MenuVarImage() => ieq(i, 2)
    | MenuVarEditText() => false
    | MenuVarReadText() => false
    | MenuVarTreeEmpty() => false
    | MenuVarSort() => false

fun draw_row_mark(f: !Font, r: !Rend, px: int, iy: int, pw: int, marked: bool): void =
    if marked then
        ui_draw_icon(
            f,
            r,
            UI_ICON_TICK,
            isub(iadd(px, pw), 28),
            iadd(iy, idiv(isub(UI_MENU_ITEM_HEIGHT, 14), 2)),
            14,
            col_text()
        )
    else
        ()

fun draw_root_rows_m{n,i:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    mv: MenuVariant,
    sub: SubmenuL1,
    mx: int,
    my: int,
    mw: int,
    idx: int(i),
    hit_i: int,
    checked: int
): void =
    if left = 0 then
        ()
    else let
        val row_sub = menu_var_submenu(mv, idx)
        val sub_open = not(is_sub_none(sub)) andalso sub_menu_eq(row_sub, sub)
        val iy = iadd(my, menu_var_row_y(mv, idx))
        val () = draw_menu_row(
            f,
            r,
            mx,
            iy,
            mw,
            menu_var_label(mv, idx),
            var_sep_before(mv, idx),
            ieq(hit_i, idx) orelse sub_open,
            not(is_sub_none(row_sub)),
            var_is_danger(mv, idx)
        )
        val () = draw_row_mark(f, r, mx, iy, mw, ieq(checked, idx))
    in
        draw_root_rows_m(left - 1, f, r, mv, sub, mx, my, mw, idx + 1, hit_i, checked)
    end

fun draw_sub_rows_m{n,i:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    sub: SubmenuL1,
    sx: int,
    sy: int,
    sw: int,
    idx: int(i),
    hit_i: int
): void =
    if left = 0 then
        ()
    else let
        val iy = iadd(sy, menu_sub_row_y(sub, idx))
        val () = draw_menu_row(
            f,
            r,
            sx,
            iy,
            sw,
            menu_sub_label(sub, idx),
            sub_sep_before(sub, idx),
            ieq(hit_i, idx),
            false,
            false
        )
    in
        draw_sub_rows_m(left - 1, f, r, sub, sx, sy, sw, idx + 1, hit_i)
    end

implement draw_menu_v2(f, r, mv, sub, mx, my, mw, sx, sy, sw, hx, hy, checked) = let
    val n = menu_var_count(mv)
    val mh = menu_var_height(mv)
    val hit_r = menu_hit_root(mv, mx, my, mw, hx, hy)
    val () =
        if igt(n, 0) then (
            ui_pane_begin(r, mx, my, mw, mh, col_menu());
            draw_root_rows_m(n, f, r, mv, sub, mx, my, mw, 0, hit_r, checked)
        ) else
            ()
    val sn = menu_sub_count(sub)
    val sh = menu_sub_height(sub)
    val hit_s = menu_hit_sub(sub, sx, sy, sw, hx, hy)
in
    if igt(sn, 0) then (
        ui_pane_begin(r, sx, sy, sw, sh, col_menu());
        draw_sub_rows_m(sn, f, r, sub, sx, sy, sw, 0, hit_s)
    ) else
        ()
end

implement draw_prompt(f, r, b, prompt) =
    if is_prompt_newfile(prompt) orelse is_prompt_newfolder(prompt) then let
        val title =
            if is_prompt_newfile(prompt) then
                "Yeni Dosya:"
            else
                "Yeni Klasör:"
        val () = ui_pane_begin(r, 12, 68, 256, 56, col_menu())
        val () = draw_s(f, r, 18, 72, title, col_accent_hi())
        val n = buf_len(b)
        val () = ui_line_edit_draw(f, r, 16, 92, 248, 26, b, n, n, On, "İsim girin...")
    in
    end else
        seen_buf(b) (* only the new-file and new-folder prompts draw a box; for any other kind b is merely borrowed *)

(* The start of the UTF-8 character that ends at n (at most n bytes back, so prev <= n). *)
fun buf_utf8_prev{n:nat}(b: !Buf, n: int(n)): [p:nat | p <= n] int(p) =
    if n <= 1 then
        0
    else let
        fun back{lim,k:nat | k <= n} .<lim>. (
            b: !Buf,
            k: int(k),
            lim: int(lim)
        ): [p:nat | p <= n] int(p) =
            if lim > 0 then (
                if k <= 0 then
                    0
                else let
                    val by = buf_peek(b, k - 1)
                in
                    if by < 128 orelse by >= 192 then
                        k - 1
                    else
                        back(b, k - 1, lim - 1)
                end
            ) else
                n - 1 (* four continuation bytes: malformed, drop one byte *)
    in
        back(b, n, 4)
    end

fun edit_backspace(b: &Buf >> Buf): EditResult = let
    val n = airlock_int(buf_len(b))
in
    if n > 0 then let
        val prev = buf_utf8_prev(b, n)
        val () = buf_truncate(b, prev)
    in
        EditChanged
    end else
        EditChanged
end

(* The first n bytes of the indexed scratch are the typed text (n <= capacity). *)
fun push_typed_run{m:nat}{n,j:nat | n <= m; j <= n} .<n-j>. (
    b: &Buf >> Buf,
    scratch: !BufN(m),
    n: int(n),
    j: int(j)
): void =
    if j >= n then
        ()
    else let
        val by = bufn_get(scratch, j)
        val () =
            if ige(by, 32) andalso ine(by, 127) then
                buf_push(b, by)
            else
                ()
    in
        push_typed_run(b, scratch, n, j + 1)
    end

(* The typed bytes: their length is at most the capacity, so every read is proven. *)
fun edit_insert_typed{m:nat}(b: &Buf >> Buf, text: !BufN(m)): int = let
    val before = buf_len(b)
    val () = push_typed_run(b, text, bufn_len(text), 0)
in
    isub(buf_len(b), before)
end

implement edit_line(b, k, text) =
    if key_press_ctrl(k) then
        EditNone
    else if key_press_is(k, KeyBackspace) then
        edit_backspace(b)
    else if key_press_is(k, KeyReturn) then
        EditSubmit
    else if key_press_is(k, KeyEscape) then
        EditCancel
    else let
        val added = edit_insert_typed(b, text)
    in
        if igt(added, 0) then EditChanged else EditNone
    end

(* The menus' rows: which action, label and submenu each row has, and how many rows a menu has.
   The numbers are small constants, so every sum below is proven (arith_strict); the pixels
   those rows take are in ui_menu.dats. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

staload "mem.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tree/ui_tree.sats"
staload "ui_workspace/commands/ui_menu.sats"

(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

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

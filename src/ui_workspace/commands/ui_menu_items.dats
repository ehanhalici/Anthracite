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

implement is_sub_none(s) = sub_menu_code(s) = 0

implement sub_menu_eq(a, b) = sub_menu_code(a) = sub_menu_code(b)

(* Codes: 0 none, 100+ wrap, 200+ prefix, 300+ insert, 400+ clip, 500+ tree, 600+ sort. *)
fn wrap_edit_code(e: WrapEdit):<> [r:nat | r <= 8] int(r) =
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

fn prefix_edit_code(e: PrefixEdit):<> [r:nat | r <= 8] int(r) =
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

fn insert_edit_code(e: InsertEdit):<> [r:nat | r <= 2] int(r) =
    case+ e of
    | InsertTable() => 0
    | InsertCallout() => 1
    | InsertHr() => 2

fn clip_action_code(c: ClipAction):<> [r:nat | r <= 7] int(r) =
    case+ c of
    | ClipCut() => 0
    | ClipCopy() => 1
    | ClipPaste() => 2
    | ClipPastePlain() => 3
    | ClipSelectAll() => 4
    | ClipImgCopy() => 5
    | ClipImgReveal() => 6
    | ClipImgRemove() => 7

fn shell_action_code(a: ShellAction):<> [r:nat | r <= 5] int(r) =
    case+ a of
    | ShellMode() => 0
    | ShellFind() => 1
    | ShellCloseNote() => 2
    | ShellFiles() => 3
    | ShellVault() => 4
    | ShellSettings() => 5

fn tree_action_code(t: TreeAction):<> [r:nat | r <= 4] int(r) =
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
    | CtxShell(a) => 700 + shell_action_code(a)

implement context_action_free(a) =
    case+ a of
    | ~CtxNone() => ()
    | ~CtxWrap(_) => ()
    | ~CtxPrefix(_) => ()
    | ~CtxInsert(_) => ()
    | ~CtxClip(_) => ()
    | ~CtxTree(_) => ()
    | ~CtxSort(_) => ()
    | ~CtxShell(_) => ()

implement menu_var_count(mv) =
    case+ mv of
    | MenuVarEditText() => 10
    | MenuVarImage() => 3
    | MenuVarReadText() => 2
    | MenuVarTreeItem() => 5
    | MenuVarTreeEmpty() => 2
    | MenuVarSort() => 6
    | MenuVarNote() => 3
    | MenuVarProgram() => 3

implement menu_sub_count(sub) =
    case+ sub of
    | SubNone() => 0
    | SubFormat() => 4
    | SubParagraph() => 9
    | SubInsert() => 6

fn edit_text_action{i:nat | i < 10}(i: int(i)):<> ContextAction =
    case+ i of
    | 0 => CtxWrap(WrapWikiLink())
    | 1 => CtxWrap(WrapExtLink())
    | 5 => CtxClip(ClipCut())
    | 6 => CtxClip(ClipCopy())
    | 7 => CtxClip(ClipPaste())
    | 8 => CtxClip(ClipPastePlain())
    | 9 => CtxClip(ClipSelectAll())
    | _ (* 2, 3, 4: the submenus *) => CtxNone()

fn tree_item_action{i:nat | i < 5}(i: int(i)):<> ContextAction =
    case+ i of
    | 0 => CtxTree(TreeActNewNote())
    | 1 => CtxTree(TreeActNewDir())
    | 2 => CtxTree(TreeActDuplicate())
    | 3 => CtxTree(TreeActRename())
    | _ (* 4 *) => CtxTree(TreeActDelete())

fn note_action{i:nat | i < 3}(i: int(i)):<> ShellAction =
    if i = 0 then
        ShellMode()
    else if i = 1 then
        ShellFind()
    else
        ShellCloseNote()

fn program_action{i:nat | i < 3}(i: int(i)):<> ShellAction =
    if i = 0 then
        ShellFiles()
    else if i = 1 then
        ShellVault()
    else
        ShellSettings()

implement menu_var_action(mv, idx) =
    case+ mv of
    | MenuVarEditText() => edit_text_action(idx)
    | MenuVarImage() =>
        if idx = 0 then
            CtxClip(ClipImgCopy())
        else if idx = 1 then
            CtxClip(ClipImgReveal())
        else
            CtxClip(ClipImgRemove())
    | MenuVarReadText() =>
        if idx = 0 then
            CtxClip(ClipCopy())
        else
            CtxClip(ClipSelectAll())
    | MenuVarTreeItem() => tree_item_action(idx)
    | MenuVarTreeEmpty() =>
        if idx = 0 then
            CtxTree(TreeActNewNote())
        else
            CtxTree(TreeActNewDir())
    | MenuVarSort() => CtxSort(tree_sort_of_code(idx))
    | MenuVarNote() => CtxShell(note_action(idx))
    | MenuVarProgram() => CtxShell(program_action(idx))

fn sub_para_action{i:nat | i < 9}(i: int(i)):<> ContextAction =
    case+ i of
    | 0 => CtxPrefix(PrefixBulletList())
    | 1 => CtxPrefix(PrefixNumberList())
    | 2 => CtxPrefix(PrefixTaskList())
    | 3 => CtxPrefix(PrefixHeading1())
    | 4 => CtxPrefix(PrefixHeading2())
    | 5 => CtxPrefix(PrefixHeading3())
    | 6 => CtxPrefix(PrefixHeading4())
    | 7 => CtxPrefix(PrefixHeading5())
    | _ (* 8 *) => CtxPrefix(PrefixHeading6())

fn sub_insert_action{i:nat | i < 6}(i: int(i)):<> ContextAction =
    case+ i of
    | 0 => CtxWrap(WrapFootnote())
    | 1 => CtxInsert(InsertTable())
    | 2 => CtxInsert(InsertCallout())
    | 3 => CtxInsert(InsertHr())
    | 4 => CtxWrap(WrapCodeBlock())
    | _ (* 5 *) => CtxWrap(WrapMathBlock())

implement menu_sub_action(sub, idx) =
    case+ sub of
    | SubFormat() =>
        if idx = 0 then
            CtxWrap(WrapBold())
        else if idx = 1 then
            CtxWrap(WrapItalic())
        else if idx = 2 then
            CtxWrap(WrapStrike())
        else
            CtxWrap(WrapHighlight())
    | SubParagraph() => sub_para_action(idx)
    | SubInsert() => sub_insert_action(idx)

implement menu_var_submenu(mv, idx) =
    case+ mv of
    | MenuVarEditText() =>
        if idx = 2 then
            SubFormat
        else if idx = 3 then
            SubParagraph
        else if idx = 4 then
            SubInsert
        else
            SubNone
    | MenuVarImage() => SubNone
    | MenuVarReadText() => SubNone
    | MenuVarTreeItem() => SubNone
    | MenuVarTreeEmpty() => SubNone
    | MenuVarSort() => SubNone
    | MenuVarNote() => SubNone
    | MenuVarProgram() => SubNone

fn edit_text_label{i:nat | i < 10}(i: int(i)):<> string =
    case+ i of
    | 0 => "Bağlantı ekle"
    | 1 => "Dış bağlantı ekle"
    | 2 => "Biçimlendirme"
    | 3 => "Paragraf"
    | 4 => "Ekle"
    | 5 => "Kes"
    | 6 => "Kopyala"
    | 7 => "Yapıştır"
    | 8 => "Düz metin olarak yapıştır"
    | _ => "Tümünü seç"

fn tree_item_label{i:nat | i < 5}(i: int(i)):<1> string =
    if i = 0 then
        "Yeni not"
    else if i = 1 then
        "Yeni klasör"
    else if i = 2 then
        "Kopyasını oluştur"
    else if i = 3 then
        "Yeniden adlandır"
    else
        "Sil"

fn sort_label{i:nat | i < 6}(i: int(i)):<> string =
    case+ i of
    | 0 => "İsme göre sırala (A'dan Z'ye)"
    | 1 => "İsme göre sırala (Z'den A'ya)"
    | 2 => "Değiştirilme zamanına göre sırala (yeniden eskiye)"
    | 3 => "Değiştirilme zamanına göre sırala (eskiden yeniye)"
    | 4 => "Oluşturma tarihi (yeniden eskiye)"
    | _ => "Oluşturma tarihi (eskiden yeniye)"

implement menu_var_label(mv, idx) =
    case+ mv of
    | MenuVarEditText() => edit_text_label(idx)
    | MenuVarImage() =>
        if idx = 0 then
            "Görseli Kopyala"
        else if idx = 1 then
            "Dosya Konumunu Aç"
        else
            "Dokümandan Kaldır"
    | MenuVarReadText() => if idx = 0 then "Kopyala" else "Tümünü seç"
    | MenuVarTreeItem() => tree_item_label(idx)
    | MenuVarTreeEmpty() => if idx = 0 then "Yeni not" else "Yeni klasör"
    | MenuVarSort() => sort_label(idx)
    | MenuVarNote() =>
        if idx = 0 then
            "Okuma / düzenleme"
        else if idx = 1 then
            "Notta ara"
        else
            "Notu kapat"
    | MenuVarProgram() =>
        if idx = 0 then
            "Dosyalar"
        else if idx = 1 then
            "Kasayı değiştir"
        else
            "Ayarlar"

fn sub_para_label{i:nat | i < 9}(i: int(i)):<> string =
    case+ i of
    | 0 => "Madde işaretli liste"
    | 1 => "Numaralı liste"
    | 2 => "[x] İşaretli liste"
    | 3 => "Başlık 1"
    | 4 => "Başlık 2"
    | 5 => "Başlık 3"
    | 6 => "Başlık 4"
    | 7 => "Başlık 5"
    | _ => "Başlık 6"

fn sub_insert_label{i:nat | i < 6}(i: int(i)):<> string =
    case+ i of
    | 0 => "Dipnot"
    | 1 => "Tablo"
    | 2 => "Çağrı"
    | 3 => "Yatay çizgi"
    | 4 => "Kod bloğu"
    | _ => "Matematik bloğu"

implement menu_sub_label(sub, idx) =
    case+ sub of
    | SubFormat() =>
        if idx = 0 then
            "Kalın"
        else if idx = 1 then
            "İtalik"
        else if idx = 2 then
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
    | MenuVarNote() => ~1
    | MenuVarProgram() => ~1

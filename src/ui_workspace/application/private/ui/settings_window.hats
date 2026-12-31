(* ---- The settings window --------------------------------------------------------

   Opened from the top bar over the application (blurred behind it): the categories in the
   left column, the chosen one's settings on the right, scrolled when they do not fit.
   The window is 2.25 times as wide as it is tall (taller only when the left column would
   not fit) and its text has the editor's font size, made smaller only when the window is
   too small for it. While the editor font slider is dragged the window keeps the size it
   had, so the slider does not move under the pointer. Every category
   is a list of items; drawing, pressing and measuring walk the same list, so they agree on
   where each one is. Changes apply and are saved at once (config.json); the ones read at
   startup say so. Escape or "X" closes.

   A narrow window (narrow.hats) is covered whole: first by the list of the categories, then by the chosen one
   (settings_page), with a setting's buttons below its title. *)

macdef SETTINGS_MARGIN = 28
(* width : height = SETTINGS_RATIO_W : SETTINGS_RATIO_H *)
macdef SETTINGS_RATIO_W = 9
macdef SETTINGS_RATIO_H = 4
macdef SETTINGS_MAX_H = 1020
macdef SETTINGS_PAD = 24
#define SETTINGS_TABS 7
macdef SETTINGS_SCROLL_STEP = 72
macdef SETTINGS_BAR_W = 21
macdef SETTINGS_WRAP_FUEL = 64
macdef SETTINGS_SLIDER_TRACK_H = 9
macdef SETTINGS_SLIDER_HIT_PAD = 12
macdef SETTINGS_SLIDER_HIT_H = 36
macdef SETTINGS_SLIDER_KNOB = 21
macdef SETTINGS_SLIDER_MAX_W = 630
(* The sidebar width a stepper press adds or takes. *)
macdef SETTINGS_SIDEW_STEP = 20
(* The text is at most the window's width / FIT_COLS and the room's height / FIT_ROWS, so
   that a control's label and buttons and the left column's rows fit. *)
macdef SETTINGS_FIT_COLS = 36
macdef SETTINGS_FIT_ROWS = 15
(* A narrow window has its whole width for a title. *)
macdef SETTINGS_NARROW_COLS = 22

(* Screen coordinates from the window size (w PxPos, h PxSumPos) and the line height (PxNat). The
   left column is SETTINGS_TABS rows of 1.5 line heights, so the window's height, and every place
   in it, is at most SETTINGS_PX_MAX; a button is 12 line heights wide. *)
stadef SETTINGS_PX_MAX = 12 * PX_MAX + 64
typedef SettingsPx = [v:int | ~SETTINGS_PX_MAX <= v; v <= SETTINGS_PX_MAX] int(v)
typedef SettingsPxNat = [v:nat | v <= SETTINGS_PX_MAX] int(v)

(* A place reached from the window's by a few of its own widths. *)
stadef SETTINGS_SUM_MAX = 5 * SETTINGS_PX_MAX
typedef SettingsSum = [v:int | ~SETTINGS_SUM_MAX <= v; v <= SETTINGS_SUM_MAX] int(v)

typedef SettingsGeo = @{
    mx = SettingsPx,
    my = SettingsPx,
    dw = SettingsPxNat,
    dh = SettingsPxNat,
    lh = PxPos,
    btn_h = SettingsPxNat,
    row_h = PxSumPos,
    (* the categories: where the first stands, and how wide a column of them is *)
    nav_y = SettingsPx,
    nav_w = SettingsPxNat,
    (* how far below a setting's title its buttons are; 0 is beside it *)
    drop = natLte(4096),
    cx = SettingsPx,
    cy = SettingsPx,
    cw = SettingsPx,
    ch = SettingsPx,
    close_x = SettingsPx,
    close_y = SettingsPx,
    value_w = PxSumNat,
    switch_w = PxSumNat,
    button_w = SettingsPxNat
}

fun settings_room{s,l:nat | s <= PX_SUM_MAX; l <= 360}(
    size: int(s),
    least: int(l)
): [v:int | l <= v; v <= s + 360] int(v) =
    max(least, arith_sub(size, arith_mul(SETTINGS_MARGIN, 2)))

(* Half of d, truncated toward 0 as C divides: the window is centred in the room. *)
fun settings_half{d:int | ~SETTINGS_PX_MAX <= d; d <= PX_SUM_MAX}(
    d: int(d)
): [q:int | ~(6 * PX_MAX + 32) <= q; q <= 4 * PX_MAX] int(q) =
    if d >= 0 then
        arith_ndiv(d, 2)
    else
        arith_sub(0, arith_ndiv(arith_sub(0, d), 2))

(* The window's height of the ratio for the room's width: SETTINGS_MAX_H at most. *)
fun settings_tall{w,h:nat | w <= PX_MAX + 360}(
    room_w: int(w),
    room_h: int(h)
): [t:nat | t <= 1020] int(t) =
    min(
        SETTINGS_MAX_H,
        min(room_h, arith_ndiv(arith_mul(room_w, SETTINGS_RATIO_H), SETTINGS_RATIO_W))
    )

(* Taller when the left column does not fit, as far as the room allows. *)
fun settings_dh{t,h,c:nat | t <= 1020; c <= SETTINGS_PX_MAX}(
    tall: int(t),
    room_h: int(h),
    column: int(c)
): SettingsPxNat = max(tall, min(room_h, column))

fun settings_dw{w:nat | w <= PX_MAX + 360}(
    room_w: int(w),
    dh: SettingsPxNat
): [v:nat | v <= PX_MAX + 360] int(v) =
    min(room_w, arith_ndiv(arith_mul(dh, SETTINGS_RATIO_W), SETTINGS_RATIO_H))

fun settings_nav_w{d:nat | d <= PX_MAX + 360}(
    dw: int(d),
    labels: SettingsPxNat
): [v:nat | v <= PX_MAX] int(v) =
    min(arith_ndiv(arith_mul(dw, 2), 5), max(arith_ndiv(dw, 6), labels))

(* The window's text size in a (w, h) application window. *)
fun settings_font_chosen(s: &App_record): FontPx =
    (
        if is_drag_editor_font_slider(s.drag) then
            s.settings_drag_px
        else
            s.fontpx
    ): FontPx

fun settings_font_wide(s: &App_record, w: PxPos, h: PxSumPos): FontPx = let
    val room_h = settings_room(h, 160)
    val width = min(
        settings_room(w, 360),
        arith_ndiv(arith_mul(min(SETTINGS_MAX_H, room_h), SETTINGS_RATIO_W), SETTINGS_RATIO_H)
    )
    val by_w = arith_ndiv(arith_sub(width, 48), SETTINGS_FIT_COLS)
    val by_h = arith_ndiv(arith_sub(room_h, 34), SETTINGS_FIT_ROWS)
in
    min(settings_font_chosen(s), max(UI_FONT_PX_MIN, min(by_w, by_h)))
end

fun settings_font_px(s: &App_record, w: PxPos, h: PxSumPos): FontPx =
    if w < UI_NARROW_BELOW then
        min(settings_font_chosen(s), max(UI_FONT_PX_MIN, arith_ndiv(w, SETTINGS_NARROW_COLS)))
    else
        settings_font_wide(s, w, h)

(* The number of a category, in the order of the left column. *)
typedef SettingsTabIx = natLt(7)

fun settings_tab_label(i: SettingsTabIx): string =
    case+ i of
    | 1 => "Görünüm"
    | 2 => "Editör"
    | 3 => "Kaydetme"
    | 4 => "Performans"
    | 5 => "Gelişmiş"
    | 6 => "Kısayollar"
    | _ => "Genel"

fun settings_widest_tab{k:nat | k <= SETTINGS_TABS} .<SETTINGS_TABS-k>. (
    f: !Font,
    r: !Rend,
    i: int(k),
    widest: PxNat
): PxNat =
    if i >= SETTINGS_TABS then
        widest
    else let
        val label = settings_tab_label(i)
        val w = label_px(f, r, label)
    in
        settings_widest_tab(f, r, i + 1, max(widest, w))
    end

(* The largest window of the ratio that fits (w, h) with the margins, SETTINGS_MAX_H tall
   at most; where that is too low for the left column it grows taller. The font must be
   set to settings_font_px. *)
fun settings_geo_wide(f: !Font, r: !Rend, w: PxPos, h: PxSumPos): SettingsGeo = let
    val lh = max(14, font_line_h(f))
    val btn_h = arith_add(lh, arith_ndiv(lh, 2))
    val row_h = btn_h
    val room_w = settings_room(w, 360)
    val room_h = settings_room(h, 160)
    val head_h = arith_add(btn_h, SETTINGS_PAD)
    val tall = settings_tall(room_w, room_h)
    val column = arith_add(head_h, arith_add(arith_mul(row_h, SETTINGS_TABS), 20))
    val dh = settings_dh(tall, room_h, column)
    val dw = settings_dw(room_w, dh)
    val mx = settings_half(arith_sub(w, dw))
    val my = settings_half(arith_sub(h, dh))
    val labels = arith_add(settings_widest_tab(f, r, 0, 0), arith_mul(lh, 3))
    val nav_w = settings_nav_w(dw, labels)
    val cy = arith_add(my, head_h)
in
    @{
        mx = mx,
        my = my,
        dw = dw,
        dh = dh,
        lh = lh,
        btn_h = btn_h,
        row_h = row_h,
        nav_y = cy,
        nav_w = nav_w,
        drop = 0,
        cx = arith_add(mx, arith_add(nav_w, SETTINGS_PAD)),
        cy = cy,
        cw = arith_sub(dw, arith_add(nav_w, arith_mul(SETTINGS_PAD, 2))),
        ch = max(lh, arith_sub(arith_add(my, dh), arith_add(cy, 10))),
        close_x = arith_sub(arith_add(mx, dw), arith_add(btn_h, 12)),
        close_y = arith_add(my, 10),
        value_w = arith_mul(lh, 5),
        switch_w = arith_mul(lh, 5),
        button_w = arith_mul(lh, 12)
    }
end

(* A row of the list of the categories: its name and a line about it. *)
#define SETTINGS_LIST_ROW 68

fun settings_geo_narrow(f: !Font, w: PxPos, h: PxSumPos): SettingsGeo = let
    val lh = max(14, font_line_h(f))
    val btn_h = max(UI_TOUCH_SIZE, arith_add(lh, 16))
    val cy = arith_add(btn_h, 9)
in
    @{
        mx = 0,
        my = 0,
        dw = w,
        dh = h,
        lh = lh,
        btn_h = btn_h,
        row_h = SETTINGS_LIST_ROW,
        nav_y = cy,
        nav_w = w,
        drop = min(4096, arith_add(lh, 4)),
        cx = SETTINGS_PAD,
        cy = cy,
        cw = arith_sub(w, arith_mul(SETTINGS_PAD, 2)),
        ch = max(lh, arith_sub(h, cy)),
        close_x = 0,
        close_y = 0,
        value_w = arith_mul(lh, 5),
        switch_w = arith_mul(lh, 5),
        button_w = arith_mul(lh, 12)
    }
end

fun settings_geo(f: !Font, r: !Rend, w: PxPos, h: PxSumPos): SettingsGeo =
    if w < UI_NARROW_BELOW then
        settings_geo_narrow(f, w, h)
    else
        settings_geo_wide(f, r, w, h)

(* ---- The categories and their items --------------------------------------------- *)

fun settings_tab_at(i: SettingsTabIx): SettingsTab =
    case+ i of
    | 1 => SetAppearance
    | 2 => SetEditor
    | 3 => SetSaving
    | 4 => SetPerformance
    | 5 => SetAdvanced
    | 6 => SetShortcuts
    | _ => SetGeneral

fun settings_tab_code(t: SettingsTab): SettingsTabIx =
    case+ t of
    | SetGeneral() => 0
    | SetAppearance() => 1
    | SetEditor() => 2
    | SetSaving() => 3
    | SetPerformance() => 4
    | SetAdvanced() => 5
    | SetShortcuts() => 6

datatype ItemKind =
    | ItemHeading
    | ItemNote
    | ItemVaultPath
    | ItemVaultButton
    | ItemSortRow
    | ItemReadMode
    | ItemSplit
    | ItemSidebar
    | ItemSidebarWidth
    | ItemEditorSize
    | ItemDocSize
    | ItemChoice
    | ItemKeysButton
    | ItemKeyRow

(* n: the sort code or binding of a row; opt: the choice of an ItemChoice; text: a
   heading, a note or the hint under a control. *)
typedef SetItem = @{
    kind = ItemKind,
    n = Nat,
    opt = Opt,
    text = string
}

fun item_of(kind: ItemKind, text: string): SetItem =
    @{kind = kind, n = 0, opt = OptAutosave, text = text}

fun item_row(kind: ItemKind, n: Nat): SetItem = @{kind = kind, n = n, opt = OptAutosave, text = ""}

fun item_choice(o: Opt, hint: string): SetItem = @{kind = ItemChoice, n = 0, opt = o, text = hint}

fun item_heading(text: string): SetItem = item_of(ItemHeading, text)

fun item_note(text: string): SetItem = item_of(ItemNote, text)

macdef GENERAL_FIXED = 9

fun general_item(i: Nat): SetItem =
    if i >= GENERAL_FIXED then
        item_row(ItemSortRow, arith_sub(i, GENERAL_FIXED))
    else
        case+ i of
        | 0 => item_heading("Kasa")
        | 1 => item_of(ItemVaultPath, "")
        | 2 => item_of(ItemVaultButton, "")
        | 3 => item_heading("Pencere düzeni")
        | 4 => item_of(ItemReadMode, "Notu biçimlenmiş gösterir; kapalıyken düzenlenir.")
        | 5 => item_of(ItemSplit, "İki notu yan yana gösterir.")
        | 6 => item_of(ItemSidebar, "Dosya gezgini ve arama paneli.")
        | 7 => item_of(ItemSidebarWidth, "Kenarından sürükleyerek de değişir.")
        | _ => item_heading("Dosya sıralaması (dizinler her zaman üstte)")

(* A narrow window has one page and a sidebar of its own width: the three settings of those are not there. *)
#define GENERAL_NARROW 6

fun general_item_narrow(i: Nat): SetItem =
    if i >= GENERAL_NARROW - 1 then
        general_item(arith_add(min(i, 64), GENERAL_FIXED - GENERAL_NARROW))
    else
        general_item(i)

macdef APPEARANCE_ITEMS = 10

fun appearance_item(i: Nat): SetItem =
    case+ i of
    | 0 => item_heading("Yazı boyutu")
    | 1 => item_of(ItemEditorSize, "")
    | 2 => item_of(ItemDocSize, "")
    | 3 => item_heading("Dosya gezgini")
    | 4 => item_choice(OptTreeRow, "Büyük yazı boyutunda satır yazıya göre uzar.")
    | 5 => item_choice(OptTreeIndent, "Alt klasörlerin içeri kayma miktarı.")
    | 6 => item_choice(OptTipMs, "Kesilen adın tamamını gösteren kutudan önceki bekleme.")
    | 7 => item_heading("Fark penceresi")
    | 8 => item_choice(OptMergeScale, "Dosya içeriği boyutuna göre yazı ölçeği.")
    | _ =>
        item_choice(OptMergeContext, "Her değişikliğin iki yanında gösterilen aynı satır sayısı.")

fun editor_item(i: Nat): SetItem =
    case+ i of
    | 0 => item_heading("Yazma")
    | 1 => item_choice(OptIndent, "Tab tuşunun eklediği boşluk sayısı.")
    | 2 => item_choice(OptPageLines, "Page Up / Page Down ile atlanan satır sayısı.")
    | 3 => item_heading("Görünüm")
    | 4 => item_choice(
            OptCursorShape,
            "Çizgi ince bir imleçtir; blok üstündeki karakter kadar geniştir."
        )
    | 5 => item_choice(OptWrapColumns, "Metin sütununun en çok genişliği; satırlar burada sarılır.")
    | 6 => item_choice(
            OptPeekLines,
            "Okuma görünümünde bağlantının üstünde beklenince açılan önizleme kutusunun yüksekliği."
        )
    | 7 => item_choice(
            OptPeekColumns,
            "Önizleme kutusundaki metnin genişliği; satırlar burada sarılır."
        )
    | 8 => item_heading("Fare")
    | 9 => item_choice(OptWheelPx, "Tekerleğin bir adımında not bu kadar kayar.")
    | 10 => item_choice(OptWheelRows, "Dosya gezgini ve arama sonuçları için.")
    | _ => item_choice(OptDoubleClick, "İki tıklamanın çift tıklama sayılacağı en uzun ara.")

fun saving_item(i: Nat): SetItem =
    case+ i of
    | 0 => item_heading("Otomatik kayıt")
    | 1 => item_choice(OptAutosaveOn, "Kapalıyken yalnız aşağıdaki durumlarda yazılır.")
    | 2 => item_choice(OptAutosave, "Yazmayı bıraktıktan bu kadar sonra değişen notlar kaydedilir.")
    | 3 => item_heading("Her zaman")
    | 4 => item_note("Ctrl+S değişen her notu anında kaydeder.")
    | 5 => item_note(
            "Sekmeyi kapatırken, kasa değiştirirken ve çıkarken kaydedilmemiş her şey yazılır."
        )
    | _ => item_note(
            "Başka bir programın değiştirdiği notun üstüne yazılmaz: fark penceresi açılır; karar verilmeden çıkılırsa sizin metniniz \"(kaydedilmemiş)\" kopyasına yazılır."
        )

fun performance_item(i: Nat): SetItem =
    case+ i of
    | 0 => item_heading("İşlemci")
    | 1 => item_choice(
            OptWorkers,
            "Satır sarma ve çizim hazırlığı için iş parçacığı. Yeniden başlatınca uygulanır."
        )
    | 2 => item_choice(
            OptSearch,
            "Kasa aramasının kullandığı çekirdek. 1: yalnız ana çekirdek (çoğu kasada en hızlısı)."
        )
    | 3 => item_choice(OptWrap, "Uzun notların satırlarını arka planda sarar.")
    | 4 => item_heading("Bellek")
    | 5 =>
        item_choice(OptTabCache, "Kapanan sekmeler bellekte tutulur, yeniden açılışları anındadır.")
    | 6 => item_choice(OptClosedMax, "Bellekte tutulan kapalı sekme sayısı.")
    | _ => item_choice(OptClosedMb, "Kapalı sekmelerin kullanabileceği en çok bellek (tahmini).")

fun advanced_item(i: Nat): SetItem =
    case+ i of
    | 0 => item_heading("Tanılama (yeniden başlatınca uygulanır, çıktılar terminale yazılır)")
    | 1 => item_choice(OptTraceFrames, "Her karenin süresini yazar.")
    | 2 => item_choice(OptTraceMetrics, "Yazı ölçüsü önbelleğinde bulunamayanları yazar.")
    | 3 => item_choice(OptCounters, "İş parçacıklarının donanım sayaçlarını tutar.")
    | 4 => item_choice(OptJitter, "İşlerden önce rastgele kısa beklemeler ekler (hata arama).")
    | 5 => item_heading("Yalnız ortam değişkeniyle")
    | _ => item_note(
            "ANTHRACITE_CONFIG_DIR, ANTHRACITE_ARENA, ANTHRACITE_ARENA_MAX, ANTHRACITE_ARENA_NO_PREFAULT, ANTHRACITE_PERF_PROFILE, ANTHRACITE_PERF_LOG"
        )

fun shortcuts_item(i: Nat): SetItem =
    if i >= 2 then
        item_row(ItemKeyRow, arith_sub(i, 2))
    else if i = 0 then
        item_of(ItemKeysButton, "")
    else
        item_note("Kısayollar yapılandırma dizinindeki keybindings.json dosyasından okunur.")

(* The items of the open category. *)
fun settings_count(s: &App_record): [k:nat | k <= KEYMAP_MAX + 15] int(k) =
    case+ s.settings_tab of
    | SetGeneral() =>
        if is_on(s.narrow) then
            arith_add(GENERAL_NARROW, 6)
        else
            arith_add(GENERAL_FIXED, 6)
    | SetAppearance() => APPEARANCE_ITEMS
    | SetEditor() => 12
    | SetSaving() => 7
    | SetPerformance() => 8
    | SetAdvanced() => 7
    | SetShortcuts() => arith_add(2, keymap_count(s.keymap))

fun settings_item(s: &App_record, i: Nat): SetItem =
    case+ s.settings_tab of
    | SetGeneral() =>
        if is_on(s.narrow) then
            general_item_narrow(i)
        else
            general_item(i)
    | SetAppearance() => appearance_item(i)
    | SetEditor() => editor_item(i)
    | SetSaving() => saving_item(i)
    | SetPerformance() => performance_item(i)
    | SetAdvanced() => advanced_item(i)
    | SetShortcuts() => shortcuts_item(i)

(* ---- The choices' names and values ------------------------------------------------ *)

fun opt_label(o: Opt): string = let
    val sp = opt_spec(o)
in
    sp.label
end

fun opt_unit(o: Opt): string = let
    val sp = opt_spec(o)
in
    sp.unit
end

(* The step of a "+" press: the autosave pause grows faster the longer it is. *)
fun opt_step_up(o: Opt, v: OptValue): OptValue = let
    val sp = opt_spec(o)
in
    case+ sp.stepping of
    | SteppingFixed() => sp.step
    | SteppingGrowing() =>
        if v < 10 then
            1
        else if v < 60 then
            5
        else if v < 300 then
            30
        else
            60
end

(* The step of a "-" press (the autosave pause shrinks the same way, its bounds included). *)
fun opt_step_down(o: Opt, v: OptValue): OptValue = let
    val sp = opt_spec(o)
in
    case+ sp.stepping of
    | SteppingFixed() => sp.step
    | SteppingGrowing() =>
        if v <= 10 then
            1
        else if v <= 60 then
            5
        else if v <= 300 then
            30
        else
            60
end

fun opt_show(o: Opt): OptShow = let
    val sp = opt_spec(o)
in
    sp.show
end

fun opt_is_switch(o: Opt): bool =
    case+ opt_show(o) of
    | ShowSwitch() => true
    | ShowNumber() => false
    | ShowCaret() => false

fun caret_word(v: OptValue): string = if v <> 0 then "Blok" else "Çizgi"

(* The most threads a setting can choose: the machine's cores once the pool counted them. *)
fun thread_limit(): OptValue = let
    val cores = workers_host_cores()
in
    if cores > 0 then
        min(cores, THREAD_SETTING_MAX)
    else
        THREAD_SETTING_MAX
end

fun opt_limit(o: Opt): OptValue = let
    val sp = opt_spec(o)
in
    case+ sp.limit of
    | LimitMax() => sp.hi
    | LimitCores() => thread_limit()
end

(* ---- Heights -------------------------------------------------------------------- *)

(* An item: a wrapped text of at most SETTINGS_WRAP_FUEL lines, a button, a title over it and a line. *)
stadef SETTINGS_ITEM_H_MAX = 64 * PX_MAX + SETTINGS_PX_MAX + 2 * PX_MAX
typedef SettingsItemH = [h:nat | h <= SETTINGS_ITEM_H_MAX] int(h)

fun text_rows(f: !Font, r: !Rend, text: string, w: UiLen): [r:int | 1 <= r; r <= 64] int(r) = let
    var b: Buf = buf_make(256)
    var seg: Buf = buf_make(256)
    val () = buffer_append_string(b, text)
    val @(rows, _) = name_tip_measure(SETTINGS_WRAP_FUEL, f, r, b, 0, w, seg, 0, 0)
    val () = buf_free(b)
    val () = buf_free(seg)
in
    max(1, rows)
end

(* The height of a text wrapped in the content's width. *)
fun text_h(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    text: string
): [h:nat | h <= 64 * PX_MAX] int(h) = let
    val rows = text_rows(f, r, text, g.cw)
    val (pf | h) = arith_mul_bounded{64,PX_MAX}(rows, g.lh)
    prval () = mul_nat_nat_nat(pf)
in
    h
end

(* A control's row with its hint under it. *)
fun control_height(f: !Font, r: !Rend, g: SettingsGeo, hint: string): SettingsItemH =
    arith_add(arith_add(g.btn_h, g.drop), arith_add(text_h(f, r, g, hint), g.lh))

(* A row that chooses the order of the files. *)
fun sort_row_h(g: SettingsGeo): PxSumPos = if g.drop > 0 then UI_TOUCH_SIZE else g.row_h

fun item_height(f: !Font, r: !Rend, g: SettingsGeo, it: SetItem): SettingsItemH =
    case+ it.kind of
    | ItemHeading() => arith_add(g.lh, g.lh)
    | ItemNote() => arith_add(text_h(f, r, g, it.text), 10)
    | ItemVaultPath() => arith_add(g.lh, 10)
    | ItemVaultButton() => arith_add(g.btn_h, 12)
    | ItemSortRow() => sort_row_h(g)
    | ItemReadMode() => control_height(f, r, g, it.text)
    | ItemSplit() => control_height(f, r, g, it.text)
    | ItemSidebar() => control_height(f, r, g, it.text)
    | ItemSidebarWidth() => control_height(f, r, g, it.text)
    | ItemEditorSize() => arith_add(g.lh, 69)
    | ItemDocSize() => arith_add(g.lh, 69)
    | ItemChoice() => control_height(f, r, g, it.text)
    | ItemKeysButton() => arith_add(g.btn_h, 12)
    | ItemKeyRow() => arith_add(g.lh, 12)

(* A place in the content with left more items below it: every place to come is one too. *)
stadef CONTENT_PLACE(a:int,k:int) = 0 <= a && a + k * SETTINGS_ITEM_H_MAX <= DOC_VIEW_MAX - PX_MAX

fun height_from{k,i:nat | i + k <= I32_MAX}{a:int | CONTENT_PLACE(a,k)} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int(i),
    sum: llint(a)
): [t:nat | t <= DOC_VIEW_MAX - PX_MAX] llint(t) =
    if left = 0 then
        sum
    else let
        val it = settings_item(s, i)
        val h = item_height(f, r, g, it)
    in
        height_from(left - 1, f, r, g, s, arith_add(i, 1), sum + llint_of_int(h))
    end

(* The height of the content with its pad below, as far down as a window can reach. *)
fun settings_content_h(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record): WindowY = let
    val n = settings_count(s)
in
    docpx_offset(height_from(n, f, r, g, s, 0, 12LL), 0LL)
end

(* ---- Drawing --------------------------------------------------------------------- *)

fun settings_text(
    f: !Font,
    r: !Rend,
    text: string,
    x: DrawPlace,
    y: WindowY,
    w: UiLen,
    lh: PxNat,
    col: uint
): void = let
    var b: Buf = buf_make(256)
    var seg: Buf = buf_make(256)
    val () = buffer_append_string(b, text)
    val () = merge_paint_wrapped(SETTINGS_WRAP_FUEL, f, r, b, 0, w, seg, x, y, lh, col)
    val () = buf_free(b)
in
    buf_free(seg)
end

stadef SLIDER_W_MAX = 630
typedef SliderW = [w:int | 80 <= w; w <= SLIDER_W_MAX] int(w)

fun settings_slider_w(g: SettingsGeo): SliderW = max(80, min(SETTINGS_SLIDER_MAX_W, g.cw))

(* The size the track's point rel sets, rounded: rel <= w keeps the quotient at most the span. *)
fun slider_font_px{w:int | 80 <= w; w <= SLIDER_W_MAX}{e:nat | e <= w}(
    tw: int(w),
    rel: int(e)
): FontPx = let
    stadef SPAN = FONT_MAX - FONT_MIN
    stadef RISE = e * SPAN + ndiv(w, 2)

    prval () = quotient_le{RISE,w}()
    prval () = quotient_lt{RISE}{w}{SPAN + 1,SPAN * w + w}(mul_make{SPAN + 1,w}())
in
    arith_add(
        UI_FONT_PX_MIN,
        arith_ndiv(
            arith_add(arith_mul(rel, arith_sub(UI_FONT_PX_MAX, UI_FONT_PX_MIN)), arith_ndiv(tw, 2)),
            tw
        )
    )
end

fun settings_slider_px(x: SettingsSum, g: SettingsGeo): FontPx = let
    val tw = settings_slider_w(g)
in
    (* clamp: a press or drag left of the slider track (or past its end) sets the minimum (or maximum) *)
    slider_font_px(tw, max(0, min(tw, arith_sub(x, g.cx))))
end

(* How much of the track lies left of the size px. *)
fun slider_fill_w(tw: SliderW, px: FontPx): [v:nat | v <= 80 * SLIDER_W_MAX] int(v) = let
    val span = arith_sub(UI_FONT_PX_MAX, UI_FONT_PX_MIN)
    val (pf | rise) = arith_mul_bounded{68,SLIDER_W_MAX}(arith_sub(px, UI_FONT_PX_MIN), tw)
    prval () = mul_nat_nat_nat(pf)
in
    quotient(rise, span)
end

(* The top of the slider's track, and of a control's hint: below the item's top y. *)
fun slider_track_y(g: SettingsGeo, y: WindowY): UiIn = arith_add(y, arith_add(g.lh, 27))

fun hint_y(g: SettingsGeo, y: WindowY): WindowY =
    docpx_window(y, llint_of_int(arith_add(arith_add(g.btn_h, g.drop), 15)), 0LL)

fun draw_slider_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    title: string,
    px: FontPx,
    active: Toggle
): void = let
    val tw = settings_slider_w(g)
    var b: Buf = buf_make(16)
    val () = buffer_append_integer(b, px)
    val () = buffer_append_string(b, " px")
    val bn = buf_len(b)
    val bw = arith_add(font_width_buf(f, r, b, bn), 21)
    val () = ui_draw_fitted_text(
        f,
        r,
        g.cx,
        arith_add(y, 6),
        max(40, arith_sub(tw, bw)),
        g.lh,
        0,
        0,
        Off,
        title,
        col_text()
    )
    val () = ui_badge(
        f,
        r,
        arith_sub(arith_add(g.cx, tw), bw),
        arith_add(y, 3),
        buffer_c_string(b),
        col_bar(),
        col_accent_hi()
    )
    val () = buf_free(b)
    val sy = slider_track_y(g, y)
    val fill_w = slider_fill_w(tw, px)
    val knob_x = max(
        g.cx,
        min(
            arith_sub(arith_add(g.cx, tw), SETTINGS_SLIDER_KNOB),
            arith_sub(arith_add(g.cx, fill_w), arith_ndiv(SETTINGS_SLIDER_KNOB, 2))
        )
    )
    val () = rend_rrect_ex(
        r,
        g.cx,
        sy,
        tw,
        SETTINGS_SLIDER_TRACK_H,
        5,
        5,
        5,
        5,
        col_bar(),
        col_bar(),
        1,
        col_line(),
        1
    )
    val () =
        if fill_w > 0 then
            rend_rrect(r, g.cx, sy, fill_w, SETTINGS_SLIDER_TRACK_H, 5, col_accent())
        else
            ()
    val kc =
        if is_on(active) then
            col_white()
        else
            col_heading()
in
    rend_rrect_ex(
        r,
        knob_x,
        arith_sub(sy, 6),
        SETTINGS_SLIDER_KNOB,
        SETTINGS_SLIDER_KNOB,
        10,
        10,
        10,
        10,
        kc,
        kc,
        1,
        col_accent_hi(),
        1
    )
end

(* The "-" and "+" of a stepper, right aligned; the value sits between them. *)
fun step_plus_x(g: SettingsGeo): SettingsSum = arith_sub(arith_add(g.cx, g.cw), g.btn_h)

(* How far from the content's left edge the "-" and the switch start: their titles end before it. *)
fun step_minus_dx(
    g: SettingsGeo
): [v:int | ~4 * SETTINGS_PX_MAX <= v; v <= SETTINGS_PX_MAX] int(v) =
    arith_sub(arith_sub(g.cw, g.btn_h), arith_add(g.value_w, g.btn_h))

fun switch_dx(g: SettingsGeo): [v:int | ~2 * SETTINGS_PX_MAX <= v; v <= SETTINGS_PX_MAX] int(v) =
    arith_sub(g.cw, g.switch_w)

fun step_minus_x(g: SettingsGeo): SettingsSum = arith_add(g.cx, step_minus_dx(g))

fun switch_x(g: SettingsGeo): SettingsSum = arith_add(g.cx, switch_dx(g))

(* A setting's title: beside its buttons, room pixels wide, or over them. *)
fun draw_control_title(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: UiY,
    room: [v:int | ~4 * SETTINGS_PX_MAX <= v; v <= SETTINGS_PX_MAX] int(v),
    title: string
): void =
    if g.drop > 0 then
        ui_draw_fitted_text(f, r, g.cx, y, max(40, g.cw), g.drop, 0, 0, Off, title, col_text())
    else
        ui_draw_fitted_text(
            f,
            r,
            g.cx,
            y,
            max(40, arith_sub(room, 8)),
            g.btn_h,
            0,
            0,
            Off,
            title,
            col_text()
        )

(* The top of a setting's buttons, y below the item's top. *)
fun control_y(g: SettingsGeo, y: WindowY): UiY = arith_add(y, arith_add(g.drop, 6))

fun draw_step_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    title: string,
    value: !Buf,
    hint: string,
    hx: Px,
    hy: PxSum
): void = let
    val by = control_y(g, y)
    val mx = step_minus_x(g)
    val px = step_plus_x(g)
    val () = draw_control_title(f, r, g, arith_add(y, 6), step_minus_dx(g), title)
    val () = ui_button(
        f,
        r,
        mx,
        by,
        g.btn_h,
        g.btn_h,
        "-",
        toggle_of(in_rect(hx, hy, mx, by, g.btn_h, g.btn_h)),
        Off
    )
    val () = ui_draw_fitted_buf(
        f,
        r,
        arith_add(mx, g.btn_h),
        by,
        g.value_w,
        g.btn_h,
        4,
        4,
        On,
        value,
        col_heading()
    )
    val () = ui_button(
        f,
        r,
        px,
        by,
        g.btn_h,
        g.btn_h,
        "+",
        toggle_of(in_rect(hx, hy, px, by, g.btn_h, g.btn_h)),
        Off
    )
in
    settings_text(f, r, hint, g.cx, hint_y(g, y), g.cw, g.lh, col_muted())
end

fun draw_switch_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    title: string,
    on: Toggle,
    hint: string,
    hx: Px,
    hy: PxSum
): void = let
    val by = control_y(g, y)
    val bx = switch_x(g)
    val () = draw_control_title(f, r, g, arith_add(y, 6), switch_dx(g), title)
    val () = ui_button(
        f,
        r,
        bx,
        by,
        g.switch_w,
        g.btn_h,
        (if is_on(on) then "Açık" else "Kapalı"): string,
        toggle_of(in_rect(hx, hy, bx, by, g.switch_w, g.btn_h)),
        on
    )
in
    settings_text(f, r, hint, g.cx, hint_y(g, y), g.cw, g.lh, col_muted())
end

fun draw_number_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    title: string,
    v: PxNat,
    unit: string,
    hint: string,
    hx: Px,
    hy: PxSum
): void = let
    var b: Buf = buf_make(32)
    val () = buffer_append_integer(b, v)
    val () = buffer_append_string(b, unit)
    val () = draw_step_item(f, r, g, y, title, b, hint, hx, hy)
in
    buf_free(b)
end

fun draw_word_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    title: string,
    word: string,
    hint: string,
    hx: Px,
    hy: PxSum
): void = let
    var b: Buf = buf_make(32)
    val () = buffer_append_string(b, word)
    val () = draw_step_item(f, r, g, y, title, b, hint, hx, hy)
in
    buf_free(b)
end

fun draw_choice_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    s: &App_record,
    it: SetItem
): void = let
    val o = it.opt
    val v = opt_get(s.run, o)
in
    case+ opt_show(o) of
    | ShowSwitch() =>
        draw_switch_item(f, r, g, y, opt_label(o), toggle_of(v <> 0), it.text, s.hoverx, s.hovery)
    | ShowCaret() =>
        draw_word_item(f, r, g, y, opt_label(o), caret_word(v), it.text, s.hoverx, s.hovery)
    | ShowNumber() =>
        if v = 0 andalso opt_max(o) = 32 then
            draw_word_item(f, r, g, y, opt_label(o), "Otomatik", it.text, s.hoverx, s.hovery)
        else
            draw_number_item(f, r, g, y, opt_label(o), v, opt_unit(o), it.text, s.hoverx, s.hovery)
end

fun draw_sort_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    s: &App_record,
    code: Nat
): void = let
    val chosen = tree_sort_code(s.tree_sort) = code
    val icon = if chosen then UI_ICON_CHECK else UI_ICON_NONE
    val label = menu_var_label(MenuVarSort(), tree_sort_code(tree_sort_of_code(code)))
in
    ui_cell(
        f,
        r,
        g.cx,
        y,
        g.cw,
        sort_row_h(g),
        0,
        Off,
        Off,
        icon,
        label,
        "",
        toggle_of(chosen),
        toggle_of(in_rect(s.hoverx, s.hovery, g.cx, y, g.cw, sort_row_h(g)))
    )
end

fun draw_key_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    s: &App_record,
    idx: Nat
): void = let
    var line: Buf = buf_make(96)
    val () = keymap_format_entry(s.keymap, idx, line)
    val () =
        if buf_len(line) > 0 then let
            val () = rend_rrect(r, g.cx, y, g.cw, arith_add(g.lh, 6), 8, col_bar())
        in
            ui_draw_fitted_buf(
                f,
                r,
                g.cx,
                y,
                g.cw,
                arith_add(g.lh, 6),
                12,
                12,
                Off,
                line,
                col_muted()
            )
        end else
            ()
in
    buf_free(line)
end

fun draw_button_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: WindowY,
    label: string,
    hx: Px,
    hy: PxSum
): void = let
    val bw = min(g.button_w, g.cw)
in
    ui_button(
        f,
        r,
        g.cx,
        y,
        bw,
        g.btn_h,
        label,
        toggle_of(in_rect(hx, hy, g.cx, y, bw, g.btn_h)),
        On
    )
end

fun draw_vault_path_item(f: !Font, r: !Rend, g: SettingsGeo, y: WindowY, s: &App_record): void =
    if buf_len(s.vault) > 0 then
        ui_draw_fitted_buf(f, r, g.cx, y, g.cw, g.lh, 0, 0, Off, s.vault, col_muted())
    else
        ui_draw_fitted_text(f, r, g.cx, y, g.cw, g.lh, 0, 0, Off, "(Seçilmedi)", col_muted())

fun draw_item(f: !Font, r: !Rend, g: SettingsGeo, y: WindowY, s: &App_record, it: SetItem): void =
    case+ it.kind of
    | ItemHeading() => ui_draw_fitted_text(
            f,
            r,
            g.cx,
            arith_add(y, quotient(g.lh, 2)),
            g.cw,
            g.lh,
            0,
            0,
            Off,
            it.text,
            col_accent_hi()
        )
    | ItemNote() => settings_text(f, r, it.text, g.cx, y, g.cw, g.lh, col_muted())
    | ItemVaultPath() => draw_vault_path_item(f, r, g, y, s)
    | ItemVaultButton() => draw_button_item(f, r, g, y, "Kasayı Değiştir", s.hoverx, s.hovery)
    | ItemSortRow() => draw_sort_item(f, r, g, y, s, it.n)
    | ItemReadMode() => draw_switch_item(
            f,
            r,
            g,
            y,
            "Okuma modu",
            toggle_of(is_view_read(s.viewmode)),
            it.text,
            s.hoverx,
            s.hovery
        )
    | ItemSplit() =>
        draw_switch_item(f, r, g, y, "Bölünmüş görünüm", s.split, it.text, s.hoverx, s.hovery)
    | ItemSidebar() => draw_switch_item(
            f,
            r,
            g,
            y,
            "Yan panel",
            toggle_of(not(is_side_none(s.side))),
            it.text,
            s.hoverx,
            s.hovery
        )
    | ItemSidebarWidth() => draw_number_item(
            f,
            r,
            g,
            y,
            "Yan panel genişliği",
            s.sidew,
            " px",
            it.text,
            s.hoverx,
            s.hovery
        )
    | ItemEditorSize() => draw_slider_item(
            f,
            r,
            g,
            y,
            "Editör yazı boyutu",
            s.fontpx,
            toggle_of(is_drag_editor_font_slider(s.drag))
        )
    | ItemDocSize() => draw_slider_item(
            f,
            r,
            g,
            y,
            "Dosya içeriği boyutu",
            s.doc_fontpx,
            toggle_of(is_drag_doc_font_slider(s.drag))
        )
    | ItemChoice() => draw_choice_item(f, r, g, y, s, it)
    | ItemKeysButton() => draw_button_item(f, r, g, y, "Yenile", s.hoverx, s.hovery)
    | ItemKeyRow() => draw_key_item(f, r, g, y, s, it.n)

(* The items from the one at at in the content on; items outside the window are measured, not
   drawn. *)
fun draw_items_from{k,i:nat | i + k <= I32_MAX}{a:int | CONTENT_PLACE(a,k)} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int(i),
    at: llint(a)
): void =
    if left = 0 then
        ()
    else let
        val y = docpx_window(g.cy, at, llint_of_any_int(s.settings_scroll))
    in
        if y >= arith_add(g.cy, g.ch) then
            ()
        else let
            val it = settings_item(s, i)
            val h = item_height(f, r, g, it)
            val () =
                if y > arith_sub(g.cy, h) then
                    draw_item(f, r, g, y, s, it)
                else
                    ()
        in
            draw_items_from(left - 1, f, r, g, s, arith_add(i, 1), at + llint_of_int(h))
        end
    end

fun settings_tab_hint(i: SettingsTabIx): string =
    case+ i of
    | 1 => "Yazı boyutu, dosya gezgini"
    | 2 => "Yazma, imleç, satır genişliği"
    | 3 => "Otomatik kayıt"
    | 4 => "İşlemci ve bellek"
    | 5 => "Tanılama"
    | 6 => "Klavye kısayolları"
    | _ => "Kasa, görünüm, dosya sıralaması"

fun settings_tab_icon(i: SettingsTabIx): UiIcon =
    case+ i of
    | 1 => UI_ICON_EYE
    | 2 => UI_ICON_EDIT
    | 3 => UI_ICON_SAVE
    | 4 => UI_ICON_PULSE
    | 5 => UI_ICON_CODE
    | 6 => UI_ICON_KEYS
    | _ => UI_ICON_SETTINGS

(* The list of the categories, which has a narrow window until one is chosen. *)
fun draw_category_list{k,i:nat | i + k <= 7} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val above = arith_mul(i, SETTINGS_LIST_ROW)
        val y = docpx_window(g.cy, llint_of_int(above), llint_of_int(s.settings_scroll))
        val w = max(1, arith_sub(g.dw, 104))
        val () = ui_draw_icon(f, r, settings_tab_icon(i), 22, arith_add(y, 24), 20, col_muted())
        val name = settings_tab_label(i)
        val hint = settings_tab_hint(i)
        val () = ui_draw_fitted_text(f, r, 60, arith_add(y, 8), w, 28, 0, 0, Off, name, col_text())
        val () =
            ui_draw_fitted_text(f, r, 60, arith_add(y, 34), w, 26, 0, 0, Off, hint, col_muted())
        val () = ui_draw_icon(
            f,
            r,
            UI_ICON_RIGHT_ARROW,
            arith_sub(g.dw, 34),
            arith_add(y, 29),
            10,
            col_muted()
        )
        val () = ui_divider(r, 60, arith_add(y, SETTINGS_LIST_ROW - 1), g.dw, Horizontal)
    in
        draw_category_list(left - 1, f, r, g, s, arith_add(i, 1))
    end

fun draw_nav_from{k,i:nat | i + k <= 7} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int(i)
): void =
    if left = 0 then
        ()
    else let
        val x = arith_add(g.mx, 8)
        val (pf | above) = arith_mul_bounded{6,PX_SUM_MAX}(i, g.row_h)
        prval () = mul_nat_nat_nat(pf)
        val y = arith_add(g.nav_y, above)
        val w = arith_sub(g.nav_w, 16)
        val () = ui_cell(
            f,
            r,
            x,
            y,
            w,
            g.row_h,
            0,
            Off,
            Off,
            UI_ICON_NONE,
            settings_tab_label(i),
            "",
            toggle_of(settings_tab_code(s.settings_tab) = i),
            toggle_of(in_rect(s.hoverx, s.hovery, x, y, w, g.row_h))
        )
    in
        draw_nav_from(left - 1, f, r, g, s, arith_add(i, 1))
    end

(* The scroll is bounded where the content's height is known: nothing scrolls when it fits,
   and the last item is as far as it goes. *)
fun settings_bound_scroll(g: SettingsGeo, total: WindowY, s: &App_record >> _): void = let
    (* clamp: settings that fit the window have no scroll range *)
    val limit = max(0, arith_sub(total, g.ch))
in
    (* clamp: scrolling above the top stops there *)
    s.settings_scroll := max(0, min(limit, s.settings_scroll))
end

(* The chosen category's items and their scroll bar. *)
fun draw_settings_items(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    total: WindowY
): void = let
    val (pf_clip | outer) = rend_clip_push(r, arith_sub(g.cx, 9), g.cy, arith_add(g.cw, 18), g.ch)
    val n = settings_count(s)
    val () = draw_items_from(n, f, r, g, s, 0, 0LL)
    val () = rend_clip_pop(pf_clip | r, outer)
in
    if total > g.ch then
        ui_scroll_bar(
            r,
            arith_sub(arith_add(g.mx, g.dw), 15),
            g.cy,
            12,
            g.ch,
            Vertical,
            llint_of_any_int(total),
            g.ch,
            llint_of_any_int(s.settings_scroll),
            Off,
            toggle_of(is_drag_settings_scroll(s.drag))
        )
    else
        ()
end

fun settings_draw_wide(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record >> _): void = let
    val total = settings_content_h(f, r, g, s)
    val () = settings_bound_scroll(g, total, s)
    val () = ui_pane_begin(r, g.mx, g.my, g.dw, g.dh, col_side())
    val () = ui_draw_fitted_text(
        f,
        r,
        arith_add(g.mx, 27),
        g.close_y,
        max(40, arith_sub(g.close_x, arith_add(g.mx, 45))),
        g.btn_h,
        0,
        0,
        Off,
        "Ayarlar",
        col_heading()
    )
    val () = ui_button(
        f,
        r,
        g.close_x,
        g.close_y,
        g.btn_h,
        g.btn_h,
        "X",
        toggle_of(in_rect(s.hoverx, s.hovery, g.close_x, g.close_y, g.btn_h, g.btn_h)),
        Off
    )
    val () = ui_divider(r, g.mx, arith_sub(g.cy, 9), g.dw, Horizontal)
    val () = ui_divider(
        r,
        arith_add(g.mx, g.nav_w),
        arith_sub(g.cy, 9),
        arith_sub(arith_add(g.my, g.dh), arith_sub(g.cy, 9)),
        Vertical
    )
    val () = draw_nav_from(SETTINGS_TABS, f, r, g, s, 0)
in
    draw_settings_items(f, r, g, s, total)
end

(* The whole of a narrow window: the list of the categories, or the chosen one under its name. *)
fun settings_draw_narrow(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record >> _): void = let
    val page = is_on(s.settings_page)
    val total = (
        if page then
            settings_content_h(f, r, g, s)
        else
            SETTINGS_TABS * SETTINGS_LIST_ROW
    ): WindowY
    val () = settings_bound_scroll(g, total, s)
    val () = rend_rect(r, 0, 0, g.dw, g.dh, col_bg())
    val () = rend_rect(r, 0, 0, g.dw, g.btn_h, col_bar())
    val () = ui_divider(r, 0, g.btn_h, g.dw, Horizontal)
    val middle = px_half(arith_sub(g.btn_h, 14))
    val () = ui_draw_icon(f, r, UI_ICON_LEFT_ARROW, 17, middle, 14, col_text())
    val title =
        if page then
            settings_tab_label(settings_tab_code(s.settings_tab))
        else
            "Ayarlar"
    val room = max(40, arith_sub(g.dw, UI_TOUCH_SIZE))
    val () =
        ui_draw_fitted_text(f, r, UI_TOUCH_SIZE, 0, room, g.btn_h, 4, 4, Off, title, col_heading())
in
    if page then
        draw_settings_items(f, r, g, s, total)
    else let
        val (pf_clip | outer) = rend_clip_push(r, 0, g.cy, g.dw, g.ch)
        val () = draw_category_list(SETTINGS_TABS, f, r, g, s, 0)
    in
        rend_clip_pop(pf_clip | r, outer)
    end
end

fun settings_draw(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record >> _): void =
    if g.drop > 0 then
        settings_draw_narrow(f, r, g, s)
    else
        settings_draw_wide(f, r, g, s)

fun draw_settings_window(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () =
                if is_on(s.settings_open) then let
                    val () = font_set_px(f, settings_font_px(s, w, h))
                    val g = settings_geo(f, r, w, h)
                    val () = settings_draw(f, r, g, s)
                in
                    font_set_px(f, s.fontpx)
                end else
                    ()
        in
            fold@(a)
        end

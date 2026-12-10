(* ---- The settings window --------------------------------------------------------

   Opened from the top bar over the application (blurred behind it): the categories in the
   left column, the chosen one's settings on the right, scrolled when they do not fit.
   The window is 2.25 times as wide as it is tall (taller only when the left column would
   not fit) and its text has the editor's font size, made smaller only when the window is
   too small for it. While the editor font slider is dragged the window keeps the size it
   had, so the slider does not move under the pointer. Every category
   is a list of items; drawing, pressing and measuring walk the same list, so they agree on
   where each one is. Changes apply and are saved at once (config.json); the ones read at
   startup say so. Escape or "X" closes. *)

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

(* Screen coordinates from the window size (w PxPos, h PxSumPos) and the line height (PxNat). The
   left column is SETTINGS_TABS rows of 1.5 line heights, so the window's height, and every place
   in it, is at most SETTINGS_PX_MAX; a button is 12 line heights wide. *)
stadef SETTINGS_PX_MAX = 12 * PX_MAX + 64
typedef SettingsPx = [v:int | ~SETTINGS_PX_MAX <= v; v <= SETTINGS_PX_MAX] int(v)
typedef SettingsPxNat = [v:nat | v <= SETTINGS_PX_MAX] int(v)

typedef SettingsGeo = @{
    mx = SettingsPx,
    my = SettingsPx,
    dw = SettingsPxNat,
    dh = SettingsPxNat,
    lh = PxPos,
    btn_h = SettingsPxNat,
    row_h = SettingsPxNat,
    nav_w = SettingsPxNat,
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
fun settings_font_px(s: &App_record, w: PxPos, h: PxSumPos): int = let
    val chosen = (
        if is_drag_editor_font_slider(s.drag) then
            s.settings_drag_px
        else
            s.fontpx
    ): int
    val room_h = settings_room(h, 160)
    val width = imin(
        settings_room(w, 360),
        idiv(imul(imin(SETTINGS_MAX_H, room_h), SETTINGS_RATIO_W), SETTINGS_RATIO_H)
    )
    val by_w = idiv(isub(width, 48), SETTINGS_FIT_COLS)
    val by_h = arith_ndiv(arith_sub(room_h, 34), SETTINGS_FIT_ROWS)
in
    imin(chosen, imax(UI_FONT_PX_MIN, imin(by_w, by_h)))
end

fun settings_tab_label(i: int): string =
    if ieq(i, 1) then
        "Görünüm"
    else if ieq(i, 2) then
        "Editör"
    else if ieq(i, 3) then
        "Kaydetme"
    else if ieq(i, 4) then
        "Performans"
    else if ieq(i, 5) then
        "Gelişmiş"
    else if ieq(i, 6) then
        "Kısayollar"
    else
        "Genel"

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
        val w = font_width(f, r, c_str_ptr(label), c_strlen(label))
    in
        settings_widest_tab(f, r, i + 1, max(widest, w))
    end

(* The largest window of the ratio that fits (w, h) with the margins, SETTINGS_MAX_H tall
   at most; where that is too low for the left column it grows taller. The font must be
   set to settings_font_px. *)
fun settings_geo(f: !Font, r: !Rend, w: PxPos, h: PxSumPos): SettingsGeo = let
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
        nav_w = nav_w,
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

fun settings_hover(x: int, y: int, bx: int, by: int, bw: int, bh: int): bool =
    ige(x, bx) andalso ilt(x, iadd(bx, bw)) andalso ige(y, by) andalso ilt(y, iadd(by, bh))

(* ---- The categories and their items --------------------------------------------- *)

fun settings_tab_at(i: int): SettingsTab =
    if ieq(i, 1) then
        SetAppearance
    else if ieq(i, 2) then
        SetEditor
    else if ieq(i, 3) then
        SetSaving
    else if ieq(i, 4) then
        SetPerformance
    else if ieq(i, 5) then
        SetAdvanced
    else if ieq(i, 6) then
        SetShortcuts
    else
        SetGeneral

fun settings_tab_code(t: SettingsTab): int =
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
    | ItemFontRow
    | ItemChoice
    | ItemKeysButton
    | ItemKeyRow

(* n: the sort code, font or binding of a row; opt: the choice of an ItemChoice; text: a
   heading, a note or the hint under a control. *)
typedef SetItem = @{
    kind = ItemKind,
    n = int,
    opt = Opt,
    text = string
}

fun item_of(kind: ItemKind, text: string): SetItem =
    @{kind = kind, n = 0, opt = OptAutosave, text = text}

fun item_row(kind: ItemKind, n: int): SetItem = @{kind = kind, n = n, opt = OptAutosave, text = ""}

fun item_choice(o: Opt, hint: string): SetItem = @{kind = ItemChoice, n = 0, opt = o, text = hint}

fun item_heading(text: string): SetItem = item_of(ItemHeading, text)

fun item_note(text: string): SetItem = item_of(ItemNote, text)

macdef GENERAL_FIXED = 9

fun general_item(i: int): SetItem =
    if ieq(i, 0) then
        item_heading("Kasa")
    else if ieq(i, 1) then
        item_of(ItemVaultPath, "")
    else if ieq(i, 2) then
        item_of(ItemVaultButton, "")
    else if ieq(i, 3) then
        item_heading("Pencere düzeni")
    else if ieq(i, 4) then
        item_of(ItemReadMode, "Notu biçimlenmiş gösterir; kapalıyken düzenlenir.")
    else if ieq(i, 5) then
        item_of(ItemSplit, "İki notu yan yana gösterir.")
    else if ieq(i, 6) then
        item_of(ItemSidebar, "Dosya gezgini ve arama paneli.")
    else if ieq(i, 7) then
        item_of(ItemSidebarWidth, "Kenarından sürükleyerek de değişir.")
    else if ieq(i, 8) then
        item_heading("Dosya sıralaması (dizinler her zaman üstte)")
    else
        item_row(ItemSortRow, isub(i, GENERAL_FIXED))

macdef APPEARANCE_FIXED = 11

fun appearance_item(i: int): SetItem =
    if ieq(i, 0) then
        item_heading("Yazı boyutu")
    else if ieq(i, 1) then
        item_of(ItemEditorSize, "")
    else if ieq(i, 2) then
        item_of(ItemDocSize, "")
    else if ieq(i, 3) then
        item_heading("Dosya gezgini")
    else if ieq(i, 4) then
        item_choice(OptTreeRow, "Büyük yazı boyutunda satır yazıya göre uzar.")
    else if ieq(i, 5) then
        item_choice(OptTreeIndent, "Alt klasörlerin içeri kayma miktarı.")
    else if ieq(i, 6) then
        item_choice(OptTipMs, "Kesilen adın tamamını gösteren kutudan önceki bekleme.")
    else if ieq(i, 7) then
        item_heading("Fark penceresi")
    else if ieq(i, 8) then
        item_choice(OptMergeScale, "Dosya içeriği boyutuna göre yazı ölçeği.")
    else if ieq(i, 9) then
        item_choice(OptMergeContext, "Her değişikliğin iki yanında gösterilen aynı satır sayısı.")
    else if ieq(i, 10) then
        item_heading("Yazı tipi")
    else
        item_row(ItemFontRow, isub(i, APPEARANCE_FIXED))

fun editor_item(i: int): SetItem =
    if ieq(i, 0) then
        item_heading("Yazma")
    else if ieq(i, 1) then
        item_choice(OptIndent, "Tab tuşunun eklediği boşluk sayısı.")
    else if ieq(i, 2) then
        item_choice(OptPageLines, "Page Up / Page Down ile atlanan satır sayısı.")
    else if ieq(i, 3) then
        item_heading("Görünüm")
    else if ieq(i, 4) then
        item_choice(
            OptCursorShape,
            "Çizgi ince bir imleçtir; blok üstündeki karakter kadar geniştir."
        )
    else if ieq(i, 5) then
        item_choice(OptWrapColumns, "Metin sütununun en çok genişliği; satırlar burada sarılır.")
    else if ieq(i, 6) then
        item_choice(
            OptPeekLines,
            "Okuma görünümünde bağlantının üstünde beklenince açılan önizleme kutusunun yüksekliği."
        )
    else if ieq(i, 7) then
        item_choice(
            OptPeekColumns,
            "Önizleme kutusundaki metnin genişliği; satırlar burada sarılır."
        )
    else if ieq(i, 8) then
        item_heading("Fare")
    else if ieq(i, 9) then
        item_choice(OptWheelPx, "Tekerleğin bir adımında not bu kadar kayar.")
    else if ieq(i, 10) then
        item_choice(OptWheelRows, "Dosya gezgini ve arama sonuçları için.")
    else
        item_choice(OptDoubleClick, "İki tıklamanın çift tıklama sayılacağı en uzun ara.")

fun saving_item(i: int): SetItem =
    if ieq(i, 0) then
        item_heading("Otomatik kayıt")
    else if ieq(i, 1) then
        item_choice(OptAutosaveOn, "Kapalıyken yalnız aşağıdaki durumlarda yazılır.")
    else if ieq(i, 2) then
        item_choice(OptAutosave, "Yazmayı bıraktıktan bu kadar sonra değişen notlar kaydedilir.")
    else if ieq(i, 3) then
        item_heading("Her zaman")
    else if ieq(i, 4) then
        item_note("Ctrl+S değişen her notu anında kaydeder.")
    else if ieq(i, 5) then
        item_note(
            "Sekmeyi kapatırken, kasa değiştirirken ve çıkarken kaydedilmemiş her şey yazılır."
        )
    else
        item_note(
            "Başka bir programın değiştirdiği notun üstüne yazılmaz: fark penceresi açılır; karar verilmeden çıkılırsa sizin metniniz \"(kaydedilmemiş)\" kopyasına yazılır."
        )

fun performance_item(i: int): SetItem =
    if ieq(i, 0) then
        item_heading("İşlemci")
    else if ieq(i, 1) then
        item_choice(
            OptWorkers,
            "Satır sarma ve çizim hazırlığı için iş parçacığı. Yeniden başlatınca uygulanır."
        )
    else if ieq(i, 2) then
        item_choice(
            OptSearch,
            "Kasa aramasının kullandığı çekirdek. 1: yalnız ana çekirdek (çoğu kasada en hızlısı)."
        )
    else if ieq(i, 3) then
        item_choice(OptWrap, "Uzun notların satırlarını arka planda sarar.")
    else if ieq(i, 4) then
        item_heading("Bellek")
    else if ieq(i, 5) then
        item_choice(OptTabCache, "Kapanan sekmeler bellekte tutulur, yeniden açılışları anındadır.")
    else if ieq(i, 6) then
        item_choice(OptClosedMax, "Bellekte tutulan kapalı sekme sayısı.")
    else
        item_choice(OptClosedMb, "Kapalı sekmelerin kullanabileceği en çok bellek (tahmini).")

fun advanced_item(i: int): SetItem =
    if ieq(i, 0) then
        item_heading("Tanılama (yeniden başlatınca uygulanır, çıktılar terminale yazılır)")
    else if ieq(i, 1) then
        item_choice(OptTraceFrames, "Her karenin süresini yazar.")
    else if ieq(i, 2) then
        item_choice(OptTraceMetrics, "Yazı ölçüsü önbelleğinde bulunamayanları yazar.")
    else if ieq(i, 3) then
        item_choice(OptCounters, "İş parçacıklarının donanım sayaçlarını tutar.")
    else if ieq(i, 4) then
        item_choice(OptJitter, "İşlerden önce rastgele kısa beklemeler ekler (hata arama).")
    else if ieq(i, 5) then
        item_heading("Yalnız ortam değişkeniyle")
    else
        item_note(
            "ANTHRACITE_CONFIG_DIR, ANTHRACITE_FONT, ANTHRACITE_PRIMARY_FONT, ANTHRACITE_ARENA, ANTHRACITE_ARENA_MAX, ANTHRACITE_ARENA_NO_PREFAULT, ANTHRACITE_PERF_PROFILE, ANTHRACITE_PERF_LOG"
        )

fun shortcuts_item(i: int): SetItem =
    if ieq(i, 0) then
        item_of(ItemKeysButton, "")
    else if ieq(i, 1) then
        item_note("Kısayollar yapılandırma dizinindeki keybindings.json dosyasından okunur.")
    else
        item_row(ItemKeyRow, isub(i, 2))

fun settings_count(s: &App_record): int =
    case+ s.settings_tab of
    | SetGeneral() => arith_add(GENERAL_FIXED, 6)
    | SetAppearance() => iadd(APPEARANCE_FIXED, s.fcnt)
    | SetEditor() => 12
    | SetSaving() => 7
    | SetPerformance() => 8
    | SetAdvanced() => 7
    | SetShortcuts() => iadd(2, keymap_count(s.keymap))

fun settings_item(s: &App_record, i: int): SetItem =
    case+ s.settings_tab of
    | SetGeneral() => general_item(i)
    | SetAppearance() => appearance_item(i)
    | SetEditor() => editor_item(i)
    | SetSaving() => saving_item(i)
    | SetPerformance() => performance_item(i)
    | SetAdvanced() => advanced_item(i)
    | SetShortcuts() => shortcuts_item(i)

(* ---- The choices' names and values ------------------------------------------------ *)

fun opt_label(o: Opt): string =
    case+ o of
    | OptAutosaveOn() => "Otomatik kayıt"
    | OptAutosave() => "Kaydetme öncesi bekleme"
    | OptWorkers() => "Normal çekirdek sayısı"
    | OptSearch() => "Arama çekirdek sayısı"
    | OptWrap() => "Paralel satır sarma"
    | OptTabCache() => "Sekme önbelleği"
    | OptClosedMax() => "Tutulan kapalı sekme"
    | OptClosedMb() => "Kapalı sekme belleği"
    | OptTreeRow() => "Satır yüksekliği"
    | OptTreeIndent() => "Girinti"
    | OptTipMs() => "İpucu gecikmesi"
    | OptMergeScale() => "Yazı ölçeği"
    | OptMergeContext() => "Bağlam satırı"
    | OptIndent() => "Tab girintisi"
    | OptPageLines() => "Sayfa atlama"
    | OptWheelPx() => "Not kaydırma adımı"
    | OptWheelRows() => "Liste kaydırma adımı"
    | OptDoubleClick() => "Çift tıklama süresi"
    | OptTraceFrames() => "Kare izleme"
    | OptTraceMetrics() => "Yazı ölçüsü izleme"
    | OptJitter() => "İş parçacığı sarsıntısı"
    | OptCounters() => "Donanım sayaçları"
    | OptCursorShape() => "İmleç biçimi"
    | OptWrapColumns() => "Satır genişliği"
    | OptPeekLines() => "Önizleme satır sayısı"
    | OptPeekColumns() => "Önizleme satır genişliği"

fun opt_unit(o: Opt): string =
    case+ o of
    | OptAutosave() => " sn"
    | OptClosedMb() => " MB"
    | OptTreeRow() => " px"
    | OptTreeIndent() => " px"
    | OptWheelPx() => " px"
    | OptTipMs() => " ms"
    | OptDoubleClick() => " ms"
    | OptMergeScale() => " %"
    | OptMergeContext() => " satır"
    | OptPageLines() => " satır"
    | OptWheelRows() => " satır"
    | OptIndent() => " boşluk"
    | OptWrapColumns() => " karakter"
    | OptPeekLines() => " satır"
    | OptPeekColumns() => " karakter"
    | OptCursorShape() => ""
    | OptAutosaveOn() => ""
    | OptWorkers() => ""
    | OptSearch() => ""
    | OptWrap() => ""
    | OptTabCache() => ""
    | OptClosedMax() => ""
    | OptTraceFrames() => ""
    | OptTraceMetrics() => ""
    | OptJitter() => ""
    | OptCounters() => ""

(* The step of a "+" press: the autosave pause grows faster the longer it is. *)
fun opt_step_up(o: Opt, v: int): int =
    case+ o of
    | OptAutosave() =>
        if ilt(v, 10) then
            1
        else if ilt(v, 60) then
            5
        else if ilt(v, 300) then
            30
        else
            60
    | OptClosedMb() => 16
    | OptTreeRow() => 2
    | OptTreeIndent() => 2
    | OptTipMs() => 100
    | OptDoubleClick() => 50
    | OptMergeScale() => 25
    | OptWheelPx() => 8
    | OptWrapColumns() => 10
    | OptPeekLines() => 5
    | OptPeekColumns() => 10
    | OptCursorShape() => 1
    | OptAutosaveOn() => 1
    | OptWorkers() => 1
    | OptSearch() => 1
    | OptWrap() => 1
    | OptTabCache() => 1
    | OptClosedMax() => 1
    | OptMergeContext() => 1
    | OptIndent() => 1
    | OptPageLines() => 1
    | OptWheelRows() => 1
    | OptTraceFrames() => 1
    | OptTraceMetrics() => 1
    | OptJitter() => 1
    | OptCounters() => 1

(* The step of a "-" press (the autosave pause shrinks the same way, its bounds included). *)
fun opt_step_down(o: Opt, v: int): int =
    case+ o of
    | OptAutosave() =>
        if ile(v, 10) then
            1
        else if ile(v, 60) then
            5
        else if ile(v, 300) then
            30
        else
            60
    | OptClosedMb() => 16
    | OptTreeRow() => 2
    | OptTreeIndent() => 2
    | OptTipMs() => 100
    | OptDoubleClick() => 50
    | OptMergeScale() => 25
    | OptWheelPx() => 8
    | OptWrapColumns() => 10
    | OptPeekLines() => 5
    | OptPeekColumns() => 10
    | OptCursorShape() => 1
    | OptAutosaveOn() => 1
    | OptWorkers() => 1
    | OptSearch() => 1
    | OptWrap() => 1
    | OptTabCache() => 1
    | OptClosedMax() => 1
    | OptMergeContext() => 1
    | OptIndent() => 1
    | OptPageLines() => 1
    | OptWheelRows() => 1
    | OptTraceFrames() => 1
    | OptTraceMetrics() => 1
    | OptJitter() => 1
    | OptCounters() => 1

(* How a choice is shown: a switch (0 or 1), a number, or the caret's shape by name. *)
datatype OptShow =
    | ShowSwitch
    | ShowNumber
    | ShowCaret

fun opt_show_range(o: Opt): OptShow =
    if ieq(opt_max(o), 1) andalso ieq(opt_min(o), 0) then
        ShowSwitch()
    else
        ShowNumber()

fun opt_show(o: Opt): OptShow =
    case+ o of
    | OptCursorShape() => ShowCaret()
    | OptAutosaveOn() => opt_show_range(o)
    | OptAutosave() => opt_show_range(o)
    | OptWorkers() => opt_show_range(o)
    | OptSearch() => opt_show_range(o)
    | OptWrap() => opt_show_range(o)
    | OptTabCache() => opt_show_range(o)
    | OptClosedMax() => opt_show_range(o)
    | OptClosedMb() => opt_show_range(o)
    | OptTreeRow() => opt_show_range(o)
    | OptTreeIndent() => opt_show_range(o)
    | OptTipMs() => opt_show_range(o)
    | OptMergeScale() => opt_show_range(o)
    | OptMergeContext() => opt_show_range(o)
    | OptIndent() => opt_show_range(o)
    | OptPageLines() => opt_show_range(o)
    | OptWheelPx() => opt_show_range(o)
    | OptWheelRows() => opt_show_range(o)
    | OptDoubleClick() => opt_show_range(o)
    | OptTraceFrames() => opt_show_range(o)
    | OptTraceMetrics() => opt_show_range(o)
    | OptJitter() => opt_show_range(o)
    | OptCounters() => opt_show_range(o)
    | OptWrapColumns() => opt_show_range(o)
    | OptPeekLines() => opt_show_range(o)
    | OptPeekColumns() => opt_show_range(o)

fun opt_is_switch(o: Opt): bool =
    case+ opt_show(o) of
    | ShowSwitch() => true
    | ShowNumber() => false
    | ShowCaret() => false

fun caret_word(v: int): string = if ine(v, 0) then "Blok" else "Çizgi"

(* The most threads a setting can choose: the machine's cores once the pool counted them. *)
fun thread_limit(): int = let
    val cores = workers_host_cores()
in
    if igt(cores, 0) then
        imin(cores, THREAD_SETTING_MAX)
    else
        THREAD_SETTING_MAX
end

fun opt_limit(o: Opt): int =
    case+ o of
    | OptWorkers() => thread_limit()
    | OptSearch() => thread_limit()
    | OptAutosaveOn() => opt_max(o)
    | OptAutosave() => opt_max(o)
    | OptWrap() => opt_max(o)
    | OptTabCache() => opt_max(o)
    | OptClosedMax() => opt_max(o)
    | OptClosedMb() => opt_max(o)
    | OptTreeRow() => opt_max(o)
    | OptTreeIndent() => opt_max(o)
    | OptTipMs() => opt_max(o)
    | OptMergeScale() => opt_max(o)
    | OptMergeContext() => opt_max(o)
    | OptIndent() => opt_max(o)
    | OptPageLines() => opt_max(o)
    | OptWheelPx() => opt_max(o)
    | OptWheelRows() => opt_max(o)
    | OptDoubleClick() => opt_max(o)
    | OptTraceFrames() => opt_max(o)
    | OptTraceMetrics() => opt_max(o)
    | OptJitter() => opt_max(o)
    | OptCounters() => opt_max(o)
    | OptCursorShape() => opt_max(o)
    | OptWrapColumns() => opt_max(o)
    | OptPeekLines() => opt_max(o)
    | OptPeekColumns() => opt_max(o)

(* ---- Heights -------------------------------------------------------------------- *)

fun text_rows(f: !Font, r: !Rend, text: string, w: int): int = let
    var b: Buf = buf_make(256)
    var seg: Buf = buf_make(256)
    val () = buffer_append_string(b, text)
    val @(rows, _) = name_tip_measure(SETTINGS_WRAP_FUEL, f, r, b, 0, w, seg, 0, 0)
    val () = buf_free(b)
    val () = buf_free(seg)
in
    imax(1, rows)
end

(* A control's row with its hint under it. *)
fun control_height(f: !Font, r: !Rend, g: SettingsGeo, hint: string): int =
    iadd(g.btn_h, iadd(imul(text_rows(f, r, hint, g.cw), g.lh), g.lh))

fun item_height(f: !Font, r: !Rend, g: SettingsGeo, it: SetItem): int =
    case+ it.kind of
    | ItemHeading() => arith_add(g.lh, g.lh)
    | ItemNote() => iadd(imul(text_rows(f, r, it.text, g.cw), g.lh), 10)
    | ItemVaultPath() => arith_add(g.lh, 10)
    | ItemVaultButton() => arith_add(g.btn_h, 12)
    | ItemSortRow() => g.row_h
    | ItemReadMode() => control_height(f, r, g, it.text)
    | ItemSplit() => control_height(f, r, g, it.text)
    | ItemSidebar() => control_height(f, r, g, it.text)
    | ItemSidebarWidth() => control_height(f, r, g, it.text)
    | ItemEditorSize() => arith_add(g.lh, 69)
    | ItemDocSize() => arith_add(g.lh, 69)
    | ItemFontRow() => g.row_h
    | ItemChoice() => control_height(f, r, g, it.text)
    | ItemKeysButton() => arith_add(g.btn_h, 12)
    | ItemKeyRow() => arith_add(g.lh, 12)

fun height_from{k:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int,
    sum: int
): int =
    if left = 0 then
        sum
    else let
        val it = settings_item(s, i)
    in
        height_from(left - 1, f, r, g, s, iadd(i, 1), iadd(sum, item_height(f, r, g, it)))
    end

fun settings_content_h(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record): int = let
    val n = app_nat_gate(settings_count(s))
in
    if n >= 0 then
        iadd(height_from(n, f, r, g, s, 0, 0), 12)
    else
        0
end

(* ---- Drawing --------------------------------------------------------------------- *)

fun settings_text(
    f: !Font,
    r: !Rend,
    text: string,
    x: int,
    y: int,
    w: int,
    lh: int,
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

fun settings_slider_w(g: SettingsGeo): int = imax(80, imin(SETTINGS_SLIDER_MAX_W, g.cw))

fun settings_slider_px(x: int, g: SettingsGeo): int = let
    val tw = settings_slider_w(g)
    (* clamp: a press or drag left of the slider track (or past its end) sets the minimum (or maximum) *)
    val rel = imax(0, imin(tw, isub(x, g.cx)))
    val span = arith_sub(UI_FONT_PX_MAX, UI_FONT_PX_MIN)
in
    iadd(UI_FONT_PX_MIN, idiv(iadd(imul(rel, span), idiv(tw, 2)), tw))
end

fun slider_track_y(g: SettingsGeo, y: int): int = iadd(y, iadd(g.lh, 27))

fun draw_slider_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: int,
    title: string,
    px: int,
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
        iadd(y, 6),
        imax(40, isub(tw, bw)),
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
        isub(iadd(g.cx, tw), bw),
        iadd(y, 3),
        buffer_c_string(b),
        col_bar(),
        col_accent_hi()
    )
    val () = buf_free(b)
    val sy = slider_track_y(g, y)
    val clamped = imax(UI_FONT_PX_MIN, imin(UI_FONT_PX_MAX, px))
    val span = arith_sub(UI_FONT_PX_MAX, UI_FONT_PX_MIN)
    val fill_w = idiv(imul(isub(clamped, UI_FONT_PX_MIN), tw), span)
    val knob_x = imax(
        g.cx,
        imin(
            isub(iadd(g.cx, tw), SETTINGS_SLIDER_KNOB),
            isub(iadd(g.cx, fill_w), idiv(SETTINGS_SLIDER_KNOB, 2))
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
        if igt(fill_w, 0) then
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
        isub(sy, 6),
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
fun step_plus_x(g: SettingsGeo): int = arith_sub(arith_add(g.cx, g.cw), g.btn_h)

fun step_minus_x(g: SettingsGeo): int = isub(step_plus_x(g), iadd(g.value_w, g.btn_h))

fun switch_x(g: SettingsGeo): int = arith_sub(arith_add(g.cx, g.cw), g.switch_w)

fun draw_step_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: int,
    title: string,
    value: !Buf,
    hint: string,
    hx: int,
    hy: int
): void = let
    val by = iadd(y, 6)
    val mx = step_minus_x(g)
    val px = step_plus_x(g)
    val () = ui_draw_fitted_text(
        f,
        r,
        g.cx,
        by,
        imax(40, isub(mx, iadd(g.cx, 8))),
        g.btn_h,
        0,
        0,
        Off,
        title,
        col_text()
    )
    val () = ui_button(
        f,
        r,
        mx,
        by,
        g.btn_h,
        g.btn_h,
        "-",
        toggle_of(settings_hover(hx, hy, mx, by, g.btn_h, g.btn_h)),
        Off
    )
    val () = ui_draw_fitted_buf(
        f,
        r,
        iadd(mx, g.btn_h),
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
        toggle_of(settings_hover(hx, hy, px, by, g.btn_h, g.btn_h)),
        Off
    )
in
    settings_text(f, r, hint, g.cx, iadd(by, iadd(g.btn_h, 9)), g.cw, g.lh, col_muted())
end

fun draw_switch_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: int,
    title: string,
    on: Toggle,
    hint: string,
    hx: int,
    hy: int
): void = let
    val by = iadd(y, 6)
    val bx = switch_x(g)
    val () = ui_draw_fitted_text(
        f,
        r,
        g.cx,
        by,
        imax(40, isub(bx, iadd(g.cx, 8))),
        g.btn_h,
        0,
        0,
        Off,
        title,
        col_text()
    )
    val () = ui_button(
        f,
        r,
        bx,
        by,
        g.switch_w,
        g.btn_h,
        (if is_on(on) then "Açık" else "Kapalı"): string,
        toggle_of(settings_hover(hx, hy, bx, by, g.switch_w, g.btn_h)),
        on
    )
in
    settings_text(f, r, hint, g.cx, iadd(by, iadd(g.btn_h, 9)), g.cw, g.lh, col_muted())
end

fun draw_number_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: int,
    title: string,
    v: int,
    unit: string,
    hint: string,
    hx: int,
    hy: int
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
    y: int,
    title: string,
    word: string,
    hint: string,
    hx: int,
    hy: int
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
    y: int,
    s: &App_record,
    it: SetItem
): void = let
    val o = it.opt
    val v: int = opt_get(s.run, o)
in
    case+ opt_show(o) of
    | ShowSwitch() => draw_switch_item(
            f,
            r,
            g,
            y,
            opt_label(o),
            toggle_of(ine(v, 0)),
            it.text,
            s.hoverx,
            s.hovery
        )
    | ShowCaret() =>
        draw_word_item(f, r, g, y, opt_label(o), caret_word(v), it.text, s.hoverx, s.hovery)
    | ShowNumber() =>
        if ieq(v, 0) andalso ieq(opt_max(o), 32) then
            draw_word_item(f, r, g, y, opt_label(o), "Otomatik", it.text, s.hoverx, s.hovery)
        else
            draw_number_item(f, r, g, y, opt_label(o), v, opt_unit(o), it.text, s.hoverx, s.hovery)
end

(* A row the table does not hold leaves both buffers empty. *)
fun font_row_fill(s: &App_record, fi: int, pbuf: &Buf >> _, nbuf: &Buf >> _): void =
    case+ path_meta_row(s.fmeta, fi) of
    | ~Some_vt(row) => let
            val () =
                buffer_append_range(pbuf, s.fpaths, row.path_off, iadd(row.path_off, row.path_len))
        in
            buffer_append_range(nbuf, s.fnames, row.name_off, iadd(row.name_off, row.name_len))
        end
    | ~None_vt() => ()

fun draw_font_item(f: !Font, r: !Rend, g: SettingsGeo, y: int, s: &App_record, fi: int): void = let
    var pbuf: Buf = buf_make(256)
    var nbuf: Buf = buf_make(128)
    val () = font_row_fill(s, fi, pbuf, nbuf)
    val chosen = ieq(c_strcmp(buffer_c_string(pbuf), buffer_c_string(s.font_path)), 0)
    val icon = if chosen then UI_ICON_CHECK else UI_ICON_NONE
    val () = ui_cell(
        f,
        r,
        g.cx,
        y,
        g.cw,
        g.row_h,
        0,
        Off,
        Off,
        icon,
        buffer_c_string(nbuf),
        "",
        toggle_of(chosen),
        toggle_of(settings_hover(s.hoverx, s.hovery, g.cx, y, g.cw, g.row_h))
    )
    val () = buf_free(pbuf)
in
    buf_free(nbuf)
end

fun draw_sort_item(
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    y: int,
    s: &App_record,
    code: int
): void = let
    val chosen = ieq(tree_sort_code(s.tree_sort), code)
    val icon = if chosen then UI_ICON_CHECK else UI_ICON_NONE
    val [c:int] c = app_nat_gate(code)
    val label = (
        if c >= 0 then
            menu_var_label(MenuVarSort(), c)
        else
            ""
    ): string
in
    ui_cell(
        f,
        r,
        g.cx,
        y,
        g.cw,
        g.row_h,
        0,
        Off,
        Off,
        icon,
        label,
        "",
        toggle_of(chosen),
        toggle_of(settings_hover(s.hoverx, s.hovery, g.cx, y, g.cw, g.row_h))
    )
end

fun draw_key_item(f: !Font, r: !Rend, g: SettingsGeo, y: int, s: &App_record, idx: int): void = let
    var line: Buf = buf_make(96)
    val () = keymap_format_entry(s.keymap, idx, line)
    val () =
        if igt(buf_len(line), 0) then let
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
    y: int,
    label: string,
    hx: int,
    hy: int
): void = let
    val bw = imin(g.button_w, g.cw)
in
    ui_button(
        f,
        r,
        g.cx,
        y,
        bw,
        g.btn_h,
        label,
        toggle_of(settings_hover(hx, hy, g.cx, y, bw, g.btn_h)),
        On
    )
end

fun draw_vault_path_item(f: !Font, r: !Rend, g: SettingsGeo, y: int, s: &App_record): void =
    if igt(buf_len(s.vault), 0) then
        ui_draw_fitted_buf(f, r, g.cx, y, g.cw, g.lh, 0, 0, Off, s.vault, col_muted())
    else
        ui_draw_fitted_text(f, r, g.cx, y, g.cw, g.lh, 0, 0, Off, "(Seçilmedi)", col_muted())

fun draw_item(f: !Font, r: !Rend, g: SettingsGeo, y: int, s: &App_record, it: SetItem): void =
    case+ it.kind of
    | ItemHeading() => ui_draw_fitted_text(
            f,
            r,
            g.cx,
            iadd(y, idiv(g.lh, 2)),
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
    | ItemFontRow() => draw_font_item(f, r, g, y, s, it.n)
    | ItemChoice() => draw_choice_item(f, r, g, y, s, it)
    | ItemKeysButton() => draw_button_item(f, r, g, y, "Yenile", s.hoverx, s.hovery)
    | ItemKeyRow() => draw_key_item(f, r, g, y, s, it.n)

(* Items outside the window are measured, not drawn. *)
fun draw_items_from{k:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int,
    y: int
): void =
    if left = 0 then
        ()
    else if ige(y, arith_add(g.cy, g.ch)) then
        ()
    else let
        val it = settings_item(s, i)
        val h = item_height(f, r, g, it)
        val () =
            if igt(iadd(y, h), g.cy) then
                draw_item(f, r, g, y, s, it)
            else
                ()
    in
        draw_items_from(left - 1, f, r, g, s, iadd(i, 1), iadd(y, h))
    end

fun draw_nav_from{k:nat} .<k>. (
    left: int(k),
    f: !Font,
    r: !Rend,
    g: SettingsGeo,
    s: &App_record,
    i: int
): void =
    if left = 0 then
        ()
    else let
        val x = arith_add(g.mx, 8)
        val y = iadd(g.cy, imul(i, g.row_h))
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
            toggle_of(ieq(settings_tab_code(s.settings_tab), i)),
            toggle_of(settings_hover(s.hoverx, s.hovery, x, y, w, g.row_h))
        )
    in
        draw_nav_from(left - 1, f, r, g, s, iadd(i, 1))
    end

(* The scroll is bounded where the content's height is known: nothing scrolls when it fits,
   and the last item is as far as it goes. *)
fun settings_bound_scroll(g: SettingsGeo, total: int, s: &App_record >> _): void = let
    (* clamp: settings that fit the window have no scroll range *)
    val limit = imax(0, isub(total, g.ch))
in
    (* clamp: scrolling above the top stops there *)
    s.settings_scroll := imax(0, imin(limit, s.settings_scroll))
end

fun settings_draw(f: !Font, r: !Rend, g: SettingsGeo, s: &App_record >> _): void = let
    val total = settings_content_h(f, r, g, s)
    val () = settings_bound_scroll(g, total, s)
    val () = ui_pane_begin(r, g.mx, g.my, g.dw, g.dh, col_side())
    val () = ui_draw_fitted_text(
        f,
        r,
        arith_add(g.mx, 27),
        g.close_y,
        imax(40, arith_sub(g.close_x, arith_add(g.mx, 45))),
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
        toggle_of(settings_hover(s.hoverx, s.hovery, g.close_x, g.close_y, g.btn_h, g.btn_h)),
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
    val () = rend_clip_push(r, arith_sub(g.cx, 9), g.cy, arith_add(g.cw, 18), g.ch)
    val n = app_nat_gate(settings_count(s))
    val () =
        if n >= 0 then
            draw_items_from(n, f, r, g, s, 0, isub(g.cy, s.settings_scroll))
        else
            ()
    val () = rend_clip_pop(r)
in
    if igt(total, g.ch) then
        ui_scroll_bar(
            r,
            arith_sub(arith_add(g.mx, g.dw), 15),
            g.cy,
            12,
            g.ch,
            Vertical,
            total,
            g.ch,
            s.settings_scroll,
            Off,
            toggle_of(is_drag_settings_scroll(s.drag))
        )
    else
        ()
end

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

staload "data_font/text/font_text_draw.sats"

(* Kasa seçme penceresi: ekrana ortalı, tek sütunlu (üstte kasalar, altta yeni kasa).
   Yazı boyutu editörün yazı boyutudur; bütün dikey ölçüler satır yüksekliğinden
   türer. Uzun yollar satır sonunda kırılır (en çok VAULT_DIALOG_MAX_PATH_LINES satır,
   sığmayan kalan "…" ile biter). Çizim ve tıklama aynı geometriyi (vault_geo) kullanır. *)

macdef VAULT_DIALOG_MIN_WIDTH = 720
macdef VAULT_DIALOG_SCREEN_MARGIN = 24
(* beside the window of a narrow layout: its lines need the room *)
macdef VAULT_DIALOG_NARROW_MARGIN = 8
macdef VAULT_DIALOG_PADDING = 32
macdef VAULT_DIALOG_RADIUS = 12
macdef VAULT_DIALOG_SECTION_GAP = 20
macdef VAULT_DIALOG_LINE_GAP = 6
macdef VAULT_DIALOG_ROW_PADDING = 10
macdef VAULT_DIALOG_ROW_GAP = 6
macdef VAULT_DIALOG_ROW_RADIUS = 8
macdef VAULT_DIALOG_ICON_SIZE = 16
macdef VAULT_DIALOG_TEXT_INSET = 44
macdef VAULT_DIALOG_CHECK_INSET = 36
macdef VAULT_DIALOG_MAX_PATH_LINES = 3
macdef VAULT_DIALOG_MAX_ROWS = 8
macdef VAULT_DIALOG_INPUT_PADDING = 9
macdef VAULT_DIALOG_BUTTON_WIDTH = 110
macdef VAULT_DIALOG_FIELD_GAP = 12
macdef VAULT_DIALOG_HINT_GAP = 14
macdef VAULT_DIALOG_CLOSE_SIZE = 28
macdef VAULT_DIALOG_WIDTH_PERCENT = 55
macdef VAULT_DIALOG_MAX_HEIGHT_PERCENT = 70

(* rows: görünen kasa sayısı; overflow: sığmayan kasa sayısı. *)
(* Screen coordinates from the window size (PxPos) and the line height (PxNat). A row is at most
   VAULT_DIALOG_MAX_PATH_LINES path lines under its name (vault_path_lines_loop's fuel), so at most
   VAULT_ROW_MAX tall with its gap, and at most VAULT_DIALOG_MAX_ROWS rows are shown (vault_fit_rows'
   fuel): the window is at most VAULT_PX_MAX tall. *)
stadef VAULT_ROW_MAX = 4 * PX_MAX + 26
stadef VAULT_PX_MAX = 40 * PX_MAX
(* The rows start below the heading: at most four line heights down in the window. *)
stadef VAULT_ROWS_Y_MAX = 4 * PX_MAX
typedef VaultPx = [v:int | ~VAULT_PX_MAX <= v; v <= VAULT_PX_MAX] int(v)
(* The window's top: centred in the application window, so half of its own height above it at most. *)
typedef VaultTopY = [v:int | ~20 * PX_MAX <= v; v <= PX_MAX] int(v)
typedef VaultRows = [r:nat | r <= 8] int(r)

typedef VaultGeo = @{
    lh = PxNat,
    mx = PxNat,
    my = VaultTopY,
    dw = Px,
    dh = VaultPx,
    rows = VaultRows,
    overflow = Nat,
    list_x = PxNat,
    list_w = Px,
    rows_y = [v:nat | v <= VAULT_ROWS_Y_MAX] int(v),
    divider_y = VaultPx,
    label_y = VaultPx,
    input_y = VaultPx,
    input_w = Px,
    (* of the button beside the input *)
    button_w = PxNat,
    hint_y = VaultPx
}

typedef VaultFit = @{
    rows = VaultRows,
    used = [u:nat | u <= 8 * VAULT_ROW_MAX] int(u)
}

fun vault_row_fill(s: &App_record, vi: Nat, name: &Buf >> _, path: &Buf >> _): void = let

in
    case+ path_meta_row(s.vmeta, vi) of
    | ~Some_vt(row) => let
            val () = append_stored(path, s.vpaths, row.path_off, row.path_len, "vault_path")
        in
            append_stored(name, s.vnames, row.name_off, row.name_len, "vault_name")
        end
    | ~None_vt() => ()
end

(* ---- Yol kırma ---- *)

(* Where the line after path[off, off + fit) starts: at least one byte on, plen at most. *)
fun vault_path_next{p,o,k:nat | o < p; p <= SZ_MAX}(
    plen: int(p),
    off: int(o),
    fit: int(k)
): [e:int | o < e; e <= p] int(e) =
    if fit >= arith_sub(plen, off) then
        plen
    else
        arith_add(off, max(1, fit))

fun vault_path_lines_loop{n,a:nat | a + n <= 3}{p,o:nat | p <= SZ_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    path: !Buf,
    plen: int(p),
    off: int(o),
    text_w: UiLen,
    acc: int(a)
): [v:nat | v <= a + n] int(v) =
    if left = 0 then
        acc
    else if off >= plen then
        acc
    else let
        var tmp = buf_make(DRAW_VAULT_ITEM_PBUF_INITIAL_BYTES)
        val () = buffer_append_rest(tmp, path, off)
        val tn = buf_len(tmp)
        val fit = ui_fit_str_bytes(f, r, buf_ptr(tmp), tn, text_w)
        val () = buf_free(tmp)
        val next = vault_path_next(plen, off, fit)
    in
        vault_path_lines_loop(left - 1, f, r, path, plen, next, text_w, arith_add(acc, 1))
    end

fun vault_path_text_width(list_w: Px): [v:int | 40 <= v; v <= PX_MAX] int(v) =
    max(40, arith_sub(list_w, arith_add(VAULT_DIALOG_TEXT_INSET, VAULT_DIALOG_CHECK_INSET)))

fun vault_row_lines(
    f: !Font,
    r: !Rend,
    s: &App_record,
    list_w: Px,
    vi: Nat
): [k:int | 1 <= k; k <= 3] int(k) = let
    var nbuf = buf_make(DRAW_VAULT_ITEM_NBUF_INITIAL_BYTES)
    var pbuf = buf_make(DRAW_VAULT_ITEM_PBUF_INITIAL_BYTES)
    val () = vault_row_fill(s, vi, nbuf, pbuf)
    val plen = buf_len(pbuf)
    val lines = vault_path_lines_loop(
        VAULT_DIALOG_MAX_PATH_LINES,
        f,
        r,
        pbuf,
        plen,
        0,
        vault_path_text_width(list_w),
        0
    )
    val () = buf_free(nbuf)
    val () = buf_free(pbuf)
in
    max(1, lines)
end

fun vault_row_height{l,k:int | 0 <= l; l <= PX_MAX; 1 <= k; k <= 3}(
    lh: int(l),
    lines: int(k)
): [v:nat | v <= 4 * PX_MAX + 20] int(v) = let
    val (pf | body) = arith_mul_bounded{PX_MAX,4}(lh, arith_add(1, lines))
    prval () = arith_mul_nat_bound{PX_MAX,4}(pf)
in
    arith_add(arith_mul(VAULT_DIALOG_ROW_PADDING, 2), body)
end

(* ---- Geometri ---- *)

(* Görünen satırlar toplam yüksekliği avail'i aşana kadar eklenir. *)
fun vault_fit_rows{n,v,u:nat | n <= 8; v + n <= 8; u <= (8 - n) * VAULT_ROW_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    list_w: Px,
    lh: PxNat,
    vi: int(v),
    used: int(u),
    avail: PxSum
): VaultFit =
    if left = 0 then
        @{rows = vi, used = used}
    else if vi >= s.vcnt then
        @{rows = vi, used = used}
    else let
        val hgt = arith_add(
            vault_row_height(lh, vault_row_lines(f, r, s, list_w, vi)),
            VAULT_DIALOG_ROW_GAP
        )
    in
        if arith_add(used, hgt) > avail andalso vi > 0 then
            @{rows = vi, used = used}
        else
            vault_fit_rows(
                left - 1,
                f,
                r,
                s,
                list_w,
                lh,
                arith_add(vi, 1),
                arith_add(used, hgt),
                avail
            )
    end

fun vault_fit_visible(
    f: !Font,
    r: !Rend,
    s: &App_record,
    list_w: Px,
    lh: PxNat,
    avail: PxSum
): VaultFit =
    if s.vcnt > 0 then
        vault_fit_rows(VAULT_DIALOG_MAX_ROWS, f, r, s, list_w, lh, 0, 0, avail)
    else
        @{rows = 0, used = arith_add(lh, arith_mul(VAULT_DIALOG_ROW_PADDING, 2))}

(* Half of d, truncated toward 0 as C divides: the window is centred in the room. *)
fun vault_half{d:int | ~VAULT_PX_MAX <= d; d <= PX_MAX}(
    d: int(d)
): [q:int | d - 1 <= 2 * q; 2 * q <= d + 1] int(q) =
    if d >= 0 then
        arith_ndiv(d, 2)
    else
        arith_sub(0, arith_ndiv(arith_sub(0, d), 2))

fun vault_dw{w:int | 0 < w; w <= PX_MAX}(w: int(w)): [v:int | ~47 <= v; v <= w - 16] int(v) =
    if w < UI_NARROW_BELOW then
        arith_sub(w, arith_mul(VAULT_DIALOG_NARROW_MARGIN, 2))
    else
        min(
            arith_sub(w, arith_mul(VAULT_DIALOG_SCREEN_MARGIN, 2)),
            max(VAULT_DIALOG_MIN_WIDTH, arith_ndiv(arith_mul(w, VAULT_DIALOG_WIDTH_PERCENT), 100))
        )

fun vault_max_h(h: PxPos): [v:int | ~47 <= v; v <= PX_MAX] int(v) =
    min(
        arith_sub(h, arith_mul(VAULT_DIALOG_SCREEN_MARGIN, 2)),
        arith_ndiv(arith_mul(h, VAULT_DIALOG_MAX_HEIGHT_PERCENT), 100)
    )

(* The two buttons of a system with a window for folders share the line; the one beside a path is narrow. *)
fun vault_button_w{l:int | ~PX_MAX <= l; l <= PX_MAX}(
    list_w: int(l)
): [b:nat | b <= PX_MAX; b <= 110 || 2 * b <= l] int(b) =
    if ingress_has_folder_dialog() then
        arith_ndiv(max(0, arith_sub(list_w, VAULT_DIALOG_FIELD_GAP)), 2)
    else
        VAULT_DIALOG_BUTTON_WIDTH

fun vault_geo(f: !Font, r: !Rend, s: &App_record, w: PxPos, h: PxPos): VaultGeo = let
    val lh = font_line_h(f)
    val pad = VAULT_DIALOG_PADDING
    val gap = VAULT_DIALOG_SECTION_GAP
    val dw = vault_dw(w)
    val list_w = arith_sub(dw, arith_mul(pad, 2))
    val input_h = arith_add(lh, arith_mul(VAULT_DIALOG_INPUT_PADDING, 2))
    val rows_y = arith_add(
        arith_add(pad, arith_mul(lh, 2)),
        arith_add(arith_mul(gap, 2), arith_add(lh, VAULT_DIALOG_LINE_GAP))
    )
    val below = arith_add(
        arith_add(arith_mul(gap, 2), arith_add(lh, VAULT_DIALOG_LINE_GAP)),
        arith_add(arith_add(input_h, VAULT_DIALOG_HINT_GAP), arith_add(lh, pad))
    )
    val max_h = vault_max_h(h)
    val avail = max(vault_row_height(lh, 1), arith_sub(arith_sub(max_h, rows_y), below))
    val fit = vault_fit_visible(f, r, s, list_w, lh, avail)
    val rows = fit.rows
    (* the shown rows never exceed the stored vault count (vault_fit_rows stops at it) *)
    (* the count and the rows compared in 64 bits: past the count there is no overflow to show *)
    val count = llint_of_any_int(s.vcnt)
    val shown = llint_of_int(rows)
    val overflow = (
        if count < shown then (
            println!(
                "event=vault_dialog status=rejected reason=rows_exceed_count rows=",
                rows,
                " count=",
                s.vcnt
            );
            0
        ) else
            int_of_llint(llint_sub(count, shown))
    ): Nat
    val list_end = arith_add(rows_y, fit.used)
    val label_y = arith_add(list_end, gap)
    val input_y = arith_add(label_y, arith_add(lh, VAULT_DIALOG_LINE_GAP))
    val hint_y = arith_add(arith_add(input_y, input_h), VAULT_DIALOG_HINT_GAP)
    val dh = arith_add(arith_add(hint_y, lh), pad)
    val button_w = vault_button_w(list_w)
in
    @{
        lh = lh,
        mx = arith_ndiv(arith_sub(w, dw), 2),
        my = vault_half(arith_sub(h, dh)),
        dw = dw,
        dh = dh,
        rows = rows,
        overflow = overflow,
        list_x = pad,
        list_w = list_w,
        rows_y = rows_y,
        divider_y = arith_sub(label_y, arith_ndiv(gap, 2)),
        label_y = label_y,
        input_y = input_y,
        input_w = arith_sub(list_w, arith_add(button_w, VAULT_DIALOG_FIELD_GAP)),
        button_w = button_w,
        hint_y = hint_y
    }
end

fun vault_input_h(g: VaultGeo): VaultPx = arith_add(g.lh, arith_mul(VAULT_DIALOG_INPUT_PADDING, 2))

fun vault_row_x(g: VaultGeo): VaultPx = arith_add(g.mx, arith_sub(g.list_x, VAULT_DIALOG_ROW_GAP))

fun vault_row_w(g: VaultGeo): PxSum = arith_add(g.list_w, arith_mul(VAULT_DIALOG_ROW_GAP, 2))

fun vault_button_x(g: VaultGeo): VaultPx =
    arith_sub(arith_add(g.mx, g.dw), arith_add(VAULT_DIALOG_PADDING, g.button_w))

fun vault_close_x(g: VaultGeo): VaultPx =
    arith_sub(arith_add(g.mx, g.dw), arith_add(VAULT_DIALOG_PADDING, VAULT_DIALOG_CLOSE_SIZE))

fun vault_close_y(g: VaultGeo): UiLen =
    arith_add(
        g.my,
        arith_sub(VAULT_DIALOG_PADDING, vault_half(arith_sub(VAULT_DIALOG_CLOSE_SIZE, g.lh)))
    )

(* A row's edge on the screen, and the texts in it. *)
stadef VAULT_TEXT_MAX = 44 * PX_MAX
typedef VaultTop = [v:nat | v <= VAULT_ROWS_Y_MAX + 8 * VAULT_ROW_MAX] int(v)
typedef VaultRowY = [v:int | ~20 * PX_MAX <= v; v <= 38 * PX_MAX] int(v)

(* i. satırın üst kenarı (kart içi), önceki satırların kırılmış yükseklikleri toplanır. *)
fun vault_row_top_loop{n,j,u:nat | n + j <= 8; u <= VAULT_ROWS_Y_MAX + j * VAULT_ROW_MAX} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    g: VaultGeo,
    j: int(j),
    y: int(u)
): VaultTop =
    if left = 0 then
        y
    else let
        val lines = vault_row_lines(f, r, s, g.list_w, j)
        val next = arith_add(y, arith_add(vault_row_height(g.lh, lines), VAULT_DIALOG_ROW_GAP))
    in
        vault_row_top_loop(left - 1, f, r, s, g, arith_add(j, 1), next)
    end

fun vault_row_top(
    f: !Font,
    r: !Rend,
    s: &App_record,
    g: VaultGeo,
    vi: [k:nat | k <= 8] int(k)
): VaultTop = vault_row_top_loop(vi, f, r, s, g, 0, g.rows_y)

(* ---- Çizim ---- *)

fun vault_section_label(f: !Font, r: !Rend, x: DrawPlace, y: DrawPlace, text: string): void =
    draw_s(f, r, x, y, text, col_muted())

(* A vault row: the open vault, one under the pointer, or another. *)
datatype VaultRowState =
    | VaultRowCurrent
    | VaultRowHover
    | VaultRowPlain

fun vault_row_background(
    r: !Rend,
    x: VaultPx,
    y: VaultRowY,
    w: PxSum,
    h: VaultPx,
    state: VaultRowState
): void =
    case+ state of
    | VaultRowCurrent() => rend_rrect(r, x, y, w, h, VAULT_DIALOG_ROW_RADIUS, col_accent_soft())
    | VaultRowHover() => rend_rrect(r, x, y, w, h, VAULT_DIALOG_ROW_RADIUS, col_surface())
    | VaultRowPlain() => ()

fun draw_vault_path_lines
    {n:nat | n <= 3}
    {p,o:nat | p <= SZ_MAX}
    {t:int | ~VAULT_TEXT_MAX <= t; t <= VAULT_TEXT_MAX - n * PX_MAX}
    .<n>.
(
    left: int(n),
    f: !Font,
    r: !Rend,
    path: !Buf,
    plen: int(p),
    off: int(o),
    x: UiX,
    y: int(t),
    text_w: VaultPx,
    lh: PxNat
): void =
    if left = 0 then
        ()
    else if off >= plen then
        ()
    else let
        var tmp = buf_make(DRAW_VAULT_ITEM_PBUF_INITIAL_BYTES)
        val () = buffer_append_rest(tmp, path, off)
        val tn = buf_len(tmp)
        val fit = ui_fit_str_bytes(f, r, buf_ptr(tmp), tn, text_w)
        val next = vault_path_next(plen, off, fit)
    in
        if left = 1 then let
            val () = ui_draw_fitted_buf(f, r, x, y, text_w, lh, 0, 0, Off, tmp, col_muted())
        in
            buf_free(tmp)
        end else let
            (* why: the drawn width is not needed after painting *)
            val () = seen_int(font_draw(f, r, x, y, buf_ptr(tmp), max(1, fit), col_muted()))
            val () = buf_free(tmp)
        in
            draw_vault_path_lines(left - 1, f, r, path, plen, next, x, arith_add(y, lh), text_w, lh)
        end
    end

fun draw_vault_row_texts(
    f: !Font,
    r: !Rend,
    g: VaultGeo,
    x: VaultPx,
    y: VaultRowY,
    w: PxSum,
    name: !Buf,
    path: !Buf,
    current: Toggle
): void = let
    val tx = arith_add(x, VAULT_DIALOG_TEXT_INSET)
    val ty = arith_add(y, VAULT_DIALOG_ROW_PADDING)
    val tw = arith_sub(w, arith_add(VAULT_DIALOG_TEXT_INSET, VAULT_DIALOG_CHECK_INSET))
    val icon_y = arith_add(ty, px_half(arith_sub(g.lh, VAULT_DIALOG_ICON_SIZE)))
    val () = ui_draw_icon(
        f,
        r,
        UI_ICON_FOLDER,
        arith_add(x, 16),
        icon_y,
        VAULT_DIALOG_ICON_SIZE,
        (
            if is_on(current) then
                col_accent_hi()
            else
                col_muted()
        )
    )
    val () = ui_draw_fitted_buf(
        f,
        r,
        tx,
        ty,
        tw,
        g.lh,
        0,
        0,
        Off,
        name,
        (if is_on(current) then col_white() else col_text())
    )
    val () = draw_vault_path_lines(
        VAULT_DIALOG_MAX_PATH_LINES,
        f,
        r,
        path,
        buf_len(path),
        0,
        tx,
        arith_add(ty, g.lh),
        tw,
        g.lh
    )
in
    if is_on(current) then
        ui_draw_icon(
            f,
            r,
            UI_ICON_CHECK,
            arith_sub(arith_add(x, w), VAULT_DIALOG_CHECK_INSET),
            icon_y,
            VAULT_DIALOG_ICON_SIZE,
            col_accent_hi()
        )
    else
        ()
end

fun draw_vault_row(
    f: !Font,
    r: !Rend,
    s: &App_record,
    g: VaultGeo,
    vi: [k:nat | k <= 8] int(k)
): void = let
    var nbuf = buf_make(DRAW_VAULT_ITEM_NBUF_INITIAL_BYTES)
    var pbuf = buf_make(DRAW_VAULT_ITEM_PBUF_INITIAL_BYTES)
    val () = vault_row_fill(s, vi, nbuf, pbuf)
    val x = vault_row_x(g)
    val w = vault_row_w(g)
    val y = arith_add(g.my, vault_row_top(f, r, s, g, vi))
    val h = vault_row_height(g.lh, vault_row_lines(f, r, s, g.list_w, vi))
    val is_current = cstr_same(buffer_c_string(pbuf), buffer_c_string(s.vault))
    val is_hover = in_rect(s.hoverx, s.hovery, x, y, w, h)
    val state = (
        if is_current then
            VaultRowCurrent
        else if is_hover then
            VaultRowHover
        else
            VaultRowPlain
    ): VaultRowState
    val () = vault_row_background(r, x, y, w, h, state)
    val () = draw_vault_row_texts(f, r, g, x, y, w, nbuf, pbuf, toggle_of(is_current))
    val () = buf_free(nbuf)
in
    buf_free(pbuf)
end

fun draw_vault_rows{n,i:nat | i + n <= 8} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    s: &App_record,
    g: VaultGeo,
    vi: int(i)
): void =
    if left = 0 then
        ()
    else let
        val () = draw_vault_row(f, r, s, g, vi)
    in
        draw_vault_rows(left - 1, f, r, s, g, arith_add(vi, 1))
    end

fun draw_vault_overflow(f: !Font, r: !Rend, g: VaultGeo): void =
    if g.overflow > 0 then let
        var tb = buf_make(DRAW_VAULT_ITEM_NBUF_INITIAL_BYTES)
        val () = buffer_append_string(tb, "+")
        val () = buffer_append_integer(tb, g.overflow)
        val () = buffer_append_string(tb, " kasa daha")
        val tn = buf_len(tb)
        val tw = font_width_buf(f, r, tb, tn)
        val ly = arith_add(g.my, arith_sub(g.rows_y, arith_add(g.lh, VAULT_DIALOG_LINE_GAP)))
        val () = draw_s(
            f,
            r,
            arith_sub(arith_add(g.mx, arith_add(g.list_x, g.list_w)), tw),
            ly,
            buffer_c_string(tb),
            col_muted()
        )
    in
        buf_free(tb)
    end else
        ()

fun draw_vault_list(f: !Font, r: !Rend, s: &App_record, g: VaultGeo): void = let
    val ly = arith_add(g.my, arith_sub(g.rows_y, arith_add(g.lh, VAULT_DIALOG_LINE_GAP)))
    val () = vault_section_label(f, r, arith_add(g.mx, g.list_x), ly, "KASALAR")
in
    if g.rows <= 0 then
        draw_s(
            f,
            r,
            arith_add(g.mx, g.list_x),
            arith_add(g.my, arith_add(g.rows_y, VAULT_DIALOG_ROW_PADDING)),
            "Henüz kayıtlı kasa yok.",
            col_muted()
        )
    else let
        val () = draw_vault_rows(g.rows, f, r, s, g, 0)
    in
        draw_vault_overflow(f, r, g)
    end
end

fun draw_vault_close(f: !Font, r: !Rend, s: &App_record, g: VaultGeo): void =
    if buf_len(s.vault) > 0 then let
        val cx = vault_close_x(g)
        val cy = vault_close_y(g)
        val cs = VAULT_DIALOG_CLOSE_SIZE
        val hov = in_rect(s.hoverx, s.hovery, cx, cy, cs, cs)
        val () =
            if hov then
                rend_rrect(r, cx, cy, cs, cs, 6, col_surface())
            else
                ()
    in
        ui_draw_icon(
            f,
            r,
            UI_ICON_CLOSE,
            arith_add(cx, 8),
            arith_add(cy, 8),
            12,
            (if hov then col_heading() else col_muted())
        )
    end else
        ()

(* Where the system has a window to choose a folder with, two buttons stand in the place of the path and its button: that
   window, and the folder the system gives this program alone. *)
fun draw_vault_new_folder(f: !Font, r: !Rend, s: &App_record, g: VaultGeo): void = let
    val fx = arith_add(g.mx, g.list_x)
    val bx = vault_button_x(g)
    val py = arith_add(g.my, g.input_y)
    val ih = vault_input_h(g)
    val on_choose = in_rect(s.hoverx, s.hovery, fx, py, g.input_w, ih)
    val on_own = in_rect(s.hoverx, s.hovery, bx, py, g.button_w, ih)
    val () = rend_rect(r, fx, arith_add(g.my, g.divider_y), g.list_w, 1, col_line())
    val () = vault_section_label(f, r, fx, arith_add(g.my, g.label_y), "YENİ KASA")
    val () = ui_button(f, r, fx, py, g.input_w, ih, "Klasör seç", toggle_of(on_choose), On)
in
    ui_button(f, r, bx, py, g.button_w, ih, "Özel alan", toggle_of(on_own), Off)
end

fun draw_vault_new_field(f: !Font, r: !Rend, s: &App_record, g: VaultGeo): void = let
    val fx = arith_add(g.mx, g.list_x)
    val py = arith_add(g.my, g.input_y)
    val ih = vault_input_h(g)
    val qcaret = edit_line_caret(s.promptb, s.line_sel)
    val qmark = edit_line_mark(s.promptb, s.line_sel)
    val () = rend_rect(r, fx, arith_add(g.my, g.divider_y), g.list_w, 1, col_line())
    val () = vault_section_label(f, r, fx, arith_add(g.my, g.label_y), "YENİ KASA YOLU")
    val () = ui_line_edit_draw(
        f,
        r,
        fx,
        py,
        g.input_w,
        ih,
        s.promptb,
        qcaret,
        qmark,
        On,
        "/home/kullanici/Notlar"
    )
    val bx = vault_button_x(g)
    val hov = in_rect(s.hoverx, s.hovery, bx, py, g.button_w, ih)
in
    ui_button(f, r, bx, py, g.button_w, ih, "Aç", toggle_of(hov), On)
end

fun draw_vault_folder_hint(f: !Font, r: !Rend, g: VaultGeo): void =
    ui_draw_fitted_text(
        f,
        r,
        arith_add(g.mx, g.list_x),
        arith_add(g.my, g.hint_y),
        g.list_w,
        g.lh,
        0,
        0,
        Off,
        "Özel alan dışa kapalı.",
        col_muted()
    )

fun draw_vault_hint(f: !Font, r: !Rend, s: &App_record, g: VaultGeo): void =
    draw_s(
        f,
        r,
        arith_add(g.mx, g.list_x),
        arith_add(g.my, g.hint_y),
        (
            if buf_len(s.vault) > 0 then
                "Enter: aç    Esc: kapat"
            else
                "Enter: aç"
        ),
        col_muted()
    )

fun draw_vault_card(f: !Font, r: !Rend, s: &App_record, g: VaultGeo): void = let
    val rad = VAULT_DIALOG_RADIUS
    val () = ui_draw_shadow(r, g.mx, g.my, g.dw, g.dh, rad)
    val () = rend_rrect_ex(
        r,
        g.mx,
        g.my,
        g.dw,
        g.dh,
        rad,
        rad,
        rad,
        rad,
        col_side(),
        col_side(),
        1,
        col_line(),
        1
    )
    val lx = arith_add(g.mx, VAULT_DIALOG_PADDING)
    val () = draw_s(f, r, lx, arith_add(g.my, VAULT_DIALOG_PADDING), "Kasa seç", col_heading())
    val () = ui_draw_fitted_text(
        f,
        r,
        lx,
        arith_add(g.my, arith_add(VAULT_DIALOG_PADDING, arith_add(g.lh, VAULT_DIALOG_LINE_GAP))),
        arith_sub(g.dw, arith_mul(VAULT_DIALOG_PADDING, 2)),
        g.lh,
        0,
        0,
        Off,
        (
            if ingress_has_folder_dialog() then
                "Notların nerede dursun?"
            else
                "Bir klasörü kasa olarak seç ya da yenisini oluştur."
        ),
        col_muted()
    )
    val () = draw_vault_list(f, r, s, g)
    val () = draw_vault_close(f, r, s, g)
in
    if ingress_has_folder_dialog() then let
        val () = draw_vault_new_folder(f, r, s, g)
    in
        draw_vault_folder_hint(f, r, g)
    end else let
        val () = draw_vault_new_field(f, r, s, g)
    in
        draw_vault_hint(f, r, s, g)
    end
end

fun draw_vault_select(f: !Font, r: !Rend, a: !App, w: PxPos, h: PxPos): void =
    case+ a of
    | @APP(s) => let
            val () =
                if is_on(s.vault_select) then let
                    val () = rend_rect(r, 0, 0, w, h, col_overlay())
                    val () = font_set_px(f, s.fontpx)
                    val g = vault_geo(f, r, s, w, h)
                in
                    draw_vault_card(f, r, s, g)
                end else
                    ()
        in
            fold@(a)
        end

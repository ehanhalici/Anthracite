staload "core_runtime/work_publish.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload "os/files.sats"
staload "os/process.sats"
staload "os/cstr.sats"
staload "foundation/arith.sats"
staload "core_runtime/workers.sats"
#include "font/native/ownership/font_native_test.hats"
#include "support/test_files.hats"
#include "./../support/test_compare.hats"
#include "./../support/test_bytes.hats"
#include "support/test_errors.hats"
#include "support/test_font_files.hats"
staload "data_text/source/text_source.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_layout_px.hats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_font/resources/font_hit.sats"
staload "data_font/resources/font_paint.sats"
staload "data_font/text/font_text_draw.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/span/font_span.sats"
staload "data_font/text/span/font_span_types.sats"
staload "data_font/text/run/font_run.sats"
staload "foundation/work_tally.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_paint.sats"
staload "ui_workspace/visual/visual_query.sats"
staload "ui_workspace/visual/visual_plan.sats"
staload "ui_workspace/visual/visual_navigation.sats"
staload "effect/need.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/commands/ui_cmd.sats"
staload "ui_workspace/render/ui_render.sats"
staload "flag.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "support/frame_pixels.sats"
staload "foundation/palette.sats"
staload "core_runtime/performance.sats"
staload "os/selftest_fixture.sats"
staload "data_image/img_png.sats"
staload "data_image/img_common.sats"
#include "support/test_frame.hats"
#include "support/test_text_scan.hats"
#include "support/test_nat.hats"
#include "./../support/test_fill.hats"

(* Where these cases paint: the text at (20, 20) of a view 440 high. *)
fun test_place(): PaintPlace = @{x = 20, y = 20, scroll = 0LL, h = 440}

(* Selection fill as read back from GL: RGB bytes of col_sel() (RGBA, red in the top byte). *)
fun sel_channel{s:nat | s < 32}(shift: int s): int =
    g0uint2int_uint_int(g0uint_land_uint(g0uint_lsr_uint(col_sel(), shift), 255u))

(* Pixel i of an RGBA image is the selection colour; a pixel past the buffer is not. *)
fun is_selection_rgb{c,i:nat}(image: !BufN(c), i: int(i)): bool =
    if 4 * i + 3 <= bufn_capacity(image) then
        ieq(bufn_get(image, 4 * i), sel_channel(24))
            andalso ieq(bufn_get(image, 4 * i + 1), sel_channel(16))
            andalso ieq(bufn_get(image, 4 * i + 2), sel_channel(8))
    else
        false

extern fun native_visual_layout_cases(f: !Font, r: !Rend): Nat = "ext#native_visual_layout_cases"

fun bytes(s: string): Buf = let
    (* a fixture too long to be a size (os/cstr.sats) is empty: its expectation fails *)
    val n = (
        case+ strlen_of(s) of
        | ~StrlenFits(k) => k
        | ~StrlenTooLong() => 0
    ): Sz
    val bn = bufn_make(max(n, 1))

    fun copy{c,k,j:nat} .<k>. (left: int(k), s: string, b: !BufN(c), i: int(j)): void =
        if left = 0 then
            ()
        else if i < bufn_capacity(b) then let
            val () = bufn_set(b, i, cstr_byte(s, i))
        in
            copy(left - 1, s, b, i + 1)
        end else
            ()
in
    let
        val () = copy(n, s, bn, 0)
        var b = buf_index_close(bn)
        val () = buf_extend(b, n)
    in
        b
    end
end

fun rows{n:nat} .<n>. (left: int(n), snapshot: !VisualRows, i: Nat, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val @(ok, row) = visual_rows_at(snapshot, i)
        val+ VisualRows(text, map, lines, data, count, key, plans) = snapshot
        val starts = ilt(row.start, row.finish) orelse ieq(row.width, 0)
        val bounded = ile(row.width, key.width)
    in
        rows(left - 1, snapshot, i + 1, acc + test_miss(ok andalso starts andalso bounded))
    end

fun rows_checked(count: int, snapshot: !VisualRows): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then rows(n, snapshot, 0, 0) else 1
end

fun snapshot{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): Nat = let
    val state = doc_visual_take(d)
    val errors =
        case+ state of
        | None_vt() => 1
        | Some_vt(s) => let
                val+ VisualRows(t, m, l, data, n, k, plans) = s
            in
                rows_checked(n, s)
            end
    val () = doc_visual_put(d, state)
in
    errors
end

fun pixel{c,n,i:nat} .<n>. (
    left: int(n),
    image: !BufN(c),
    i: int(i),
    height: int,
    found: &int >> _,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val blue = is_selection_rgb(image, i)
        val x = i % 128
        val y = 127 - (i / 128)
        val () = if blue then found := (found + 1) else ()
        val error = test_miss(not(blue andalso (ige(x, 90) orelse ige(y, height))))
    in
        pixel(left - 1, image, i + 1, height, found, acc + error)
    end

fun selection{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    endpos: int
): Nat = let
    val () = doc_set_caret_move(d, 0)
    val () = doc_set_caret_extend(d, test_nat(endpos))
    val () = rend_begin(r, 640, 480)
    var scratch = buf_make(256)
    val () = visual_draw_selection(f, r, d, 20, 20, 0LL, scratch)
    val () = rend_flush(r)
    val image = buf_make(WORD16_MODULUS)
    val () = frame_sample_read(r, 128, 128, image)
    var found: int = 0
    val pixels = buf_index_open(image)
    val errors = pixel(16384, pixels, 0, test_line_step(d, 0), found, 0)
    val () = bufn_free(pixels)
    val () = buf_free(scratch)
in
    (errors + test_miss(igt(found, 0)))
end

fun caret{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), lh: PxSumNat): Nat = let
    var scratch = buf_make(256)
    val () = doc_set_caret_move(d, 0)
    val click = visual_click_source(f, d, 20, 20, 20, 20, 0LL, scratch)
    val point = visual_caret_point(f, d, 20, 20, 0LL, scratch)
    val () = buf_free(scratch)
in
    test_miss(ieq(click, 0) andalso ieq(point.x, 20) andalso ieq(point.y, 20))
end

fun font_scope{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    endpos: int
): Nat = let
    var scratch = buf_make(256)
    val old = font_get_px(f)
    val () = doc_set_caret_move(d, 2)
    val expected = visual_caret_point(f, d, 20, 20, 0LL, scratch)
    val () = font_set_px(f, 48)
    val actual = visual_caret_point(f, d, 20, 20, 0LL, scratch)
    val restored =
        ieq(font_get_px(f), 48) andalso ieq(expected.x, actual.x) andalso ieq(expected.y, actual.y)
    val pixels = selection(f, r, d, font_line_h(f), endpos)
    val () = font_set_px(f, old)
    val () = buf_free(scratch)
in
    pixels + test_miss(restored)
end

fun projected{b:bool}(state: !option_vt(VisualRows, b)): Nat =
    case+ state of
    | None_vt() => 1
    | Some_vt(rows) => let
            val+ VisualRows(text, map, lines, data, n, key, plans) = rows
            val expected = "İŞ Başlık\n"
        in
            test_miss(
                case+ strlen_of(expected) of
                | ~StrlenFits(length) =>
                    ieq(buf_len(text), length) andalso test_text_token_is(text, 0, length, expected)
                | ~StrlenTooLong() => false
            )
        end

fun markdown(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("**İŞ** [[note|Başlık]]\n")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val () = visual_layout_prepare(f, r, d, 90, ViewRead)
    val state = doc_visual_take(d)
    val errors = projected(state)
    val () = doc_visual_put(d, state)
    val () = pending_work_publish(doc_free(d))
in
    errors
end

fun hard_lines(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("A\342\200\251B\013C\r\nD")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val () = visual_layout_prepare(f, r, d, 600, ViewEdit)
    val lh = font_document_line_px(f, font_line_h(f))
    val h = doc_layout_mode(f, d, lh, Off, 680)
    val expected = ieq(doc_visual_line_rows(d, 0), 3) andalso ieq(test_line_step(d, 0), 3 * lh)
    val () = pending_work_publish(doc_free(d))
in
    test_miss(expected)
end

fun none_plan(opt: Option_vt(FontSpanLayout)): bool =
    case+ opt of
    | ~None_vt() => true
    | ~Some_vt(layout) => let
            val () = font_span_dispose(layout)
        in
            false
        end

fun none_para(opt: Option_vt(VisualParagraph)): bool =
    case+ opt of
    | ~None_vt() => true
    | ~Some_vt(p) => let
            val () = visual_paragraph_dispose(p)
        in
            false
        end

(* Empty tables hold no plan and no paragraph; a negative row or line is refused by the types. *)
fun storage_bounds_guard(): Nat = let
    val plans = visual_plans_make(0, 0)
    val paras = visual_paragraphs_make(0)
    val p1 = none_plan(visual_plans_take(plans, 0))
    val g1 = none_para(visual_paragraphs_take(paras, 0))
    val () = visual_plans_dispose(plans)
    val () = visual_paragraphs_dispose(paras)
in
    test_miss(p1 andalso g1)
end

fun unshapeable_metrics_guard(f: !Font): Nat = let
    val raw = bufn_make(2)
    val () = bufn_set(raw, 0, 255)
    val () = bufn_set(raw, 1, 254)
    val bad = buf_index_close(raw)
    val () = test_fill(bad)
    val ok = (
        case+ font_text_wrap_metrics(f, bad, 2) of
        | ~WrapMetricsRefused() => false
        | ~WrapMetricsReady(n, tables) => let
                val+ ~WrapTables(flags, advances) = tables
                val ready =
                    ieq(n, 2)
                        andalso ige(bufn_capacity(flags), 3)
                        andalso ige(bufn_capacity(advances), 12)
                        andalso ieq(bufn_get32(advances, 0), 0)
                val () = bufn_free(flags)
                val () = bufn_free(advances)
            in
                ready
            end
    ): bool
    val refused = (
        case+ font_text_wrap_metrics(f, bad, ~1) of
        | ~WrapMetricsRefused() => true
        | ~WrapMetricsReady(n, tables) => let
                val+ ~WrapTables(flags, advances) = tables
                val () = bufn_free(flags)
                val () = bufn_free(advances)
            in
                false
            end
    ): bool
    val () = buf_free(bad)
in
    test_miss(ok andalso refused)
end

fun crlf_layout_guard(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("\r\n\r\nsatır 1\r\nsatır 2\r")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val () = visual_layout_prepare(f, r, d, 80, ViewEdit)
    val s1 = snapshot(d)
    val r1 = doc_visual_line_rows(d, 2)
    val () = visual_layout_prepare(f, r, d, 80, ViewRead)
    val s2 = snapshot(d)
    val r2 = doc_visual_line_rows(d, 2)
    val () = pending_work_publish(doc_free(d))
in
    test_miss(ieq(s1, 0) andalso ieq(s2, 0) andalso igt(r1, 0) andalso igt(r2, 0))
end

fun crlf_and_guards(f: !Font, r: !Rend): Nat = let
    val crlf = crlf_layout_guard(f, r)
    val bounds = storage_bounds_guard()
    val metrics = unshapeable_metrics_guard(f)
    val () = println!("event=crlf_and_guards crlf=", crlf, " bounds=", bounds, " metrics=", metrics)
in
    crlf + bounds + metrics
end

fun navigation(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("İŞİİ İŞİİ İŞİİ İŞİİ\n")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val () = doc_set_caret_move(d, 0)
    val () = visual_layout_prepare(f, r, d, 90, ViewEdit)
    var scratch = buf_make(256)
    val height = doc_layout_mode(f, d, font_document_line_px(f, font_line_h(f)), Off, 170)
    val ts = TCons(d, buf_make(1), buf_make(1), 0LL, TNil())
    val (down, left) = tabs_visual_vertical(f, r, ts, 0, CMD_SELECT_DOWN(), scratch)
    val moved = igt(tabs_caret(down, 0), 0) andalso is_cmd(left, CMD_NONE())
    val (up, left2) = tabs_visual_vertical(f, r, down, 0, CMD_CARET_UP(), scratch)
    val returned = ieq(tabs_caret(up, 0), 0) andalso is_cmd(left2, CMD_NONE())
    val () = pending_work_publish(tabs_free(up))
    val () = buf_free(scratch)
in
    test_miss(moved andalso returned)
end

fun test(f: !Font, r: !Rend, d: &Doc >> Doc): Nat = let
    val b = bytes("İŞİİ İŞİİ İŞİİ İŞİİ\n\nبِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ\n")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val lh = font_document_line_px(f, font_line_h(f))
    val () = visual_layout_prepare(f, r, d, 90, ViewEdit)
    val h = doc_layout_mode(f, d, lh, Off, 170)
    val count = doc_visual_line_rows(d, 0)
    val geometry =
        igt(count, 1)
            andalso ieq(test_line_step(d, 0), count * lh)
            andalso ige(test_line_y(d, 2), test_line_step(d, 0))
            andalso igt(h, test_line_y(d, 2))
    val ls1 = doc_line_start(d, 1)
    val errors = snapshot(d) + font_scope(f, r, d, lh, ls1 - 1) + caret(f, d, lh)
    val () = visual_layout_prepare(f, r, d, 260, ViewEdit)
    val resized = doc_layout_mode(f, d, lh, Off, 340)
    val fewer = ilt(doc_visual_line_rows(d, 0), count)
in
    (errors + test_miss(geometry andalso fewer))
end

(* A node index outside the table is not a node of that kind. *)
fun node_is_kind{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, k: NodeKind): bool =
    case+ node_ix(doc_node_count(d), airlock_int(i)) of
    | @{found = false, at = _} => false
    | @{found = true, at = ix} => is_kind(doc_node_kind_at(d, ix), k)

fun node_is_heading{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): bool =
    case+ node_ix(doc_node_count(d), airlock_int(i)) of
    | @{found = false, at = _} => false
    | @{found = true, at = ix} => is_heading(doc_node_kind_at(d, ix))

fun byte_at_is{nD1,tD1:nat}(d: !DocOf(nD1, tD1), p: int, v: int): bool =
    case+ text_ix(doc_text_len(d), airlock_int(p)) of
    | @{found = false, at = _} => false
    | @{found = true, at = q} => ieq(doc_byte_at(d, q), v)

(* A view scrolled further than an int holds: the caret's row is far above it, and a click, below
   the text, lands on the last line. *)
fun scroll_past_int_case(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("bir\niki\n")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val () = doc_set_caret_move(d, 0)
    val () = visual_layout_prepare(f, r, d, 200, ViewEdit)
    val height = doc_layout_mode(f, d, font_document_line_px(f, font_line_h(f)), Off, 280)
    var scratch = buf_make(64)
    val point = visual_caret_point(f, d, 0, 20, 5000000000LL, scratch)
    val click = visual_click_source(f, d, 0, 20, 0, 20, 5000000000LL, scratch)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
    val () = println!("event=scroll_past_int y=", point.y, " click=", click, " height=", height)
in
    test_miss(ieq(point.y, ~1073741824)) + test_miss(ieq(click, 8))
end

fun node_ref{n,t:nat}(d: !DocOf(n, t), i: int): NodeRef =
    case+ node_ix(doc_node_count(d), airlock_int(i)) of
    | @{found = true, at = k} => k
    | @{found = false, at = _} => ~1

fun folding_and_task(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("# Baslik 1\nParagraf 1\n\nParagraf 2\n# Baslik 2\n- [ ] Gorev 1\n")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val lh = font_document_line_px(f, font_line_h(f))
    val () = visual_layout_prepare(f, r, d, 200, ViewEdit)
    val h_orig = doc_layout_mode(f, d, lh, Off, 280)
    val n0 = (
        case+ node_covering(d, 5, 0, 0LL) of
          ~Some_vt(x) => node_ref(d, x)
        | ~None_vt() => ~1
    ): NodeRef
    val ok_h0 = node_is_heading(d, n0)
    val () = doc_toggle(d, n0)
    val () = visual_layout_prepare(f, r, d, 200, ViewEdit)
    val h_folded = doc_layout_mode(f, d, lh, Off, 280)
    val ok_fold =
        ilt(h_folded, h_orig)
            andalso ieq(test_line_step(d, 1), 0)
            andalso ieq(test_line_step(d, 2), 0)
            andalso ieq(test_line_step(d, 3), 0)
    val () = doc_toggle(d, n0)
    val () = visual_layout_prepare(f, r, d, 200, ViewEdit)
    val h_restored = doc_layout_mode(f, d, lh, Off, 280)
    val ok_unfold = ieq(h_restored, h_orig) andalso igt(test_line_step(d, 1), 0)
    val task_y = test_line_y(d, 5) + (lh / 2)
    val n_task = (
        case+ node_covering(d, task_y, 0, 0LL) of
          ~Some_vt(x) => node_ref(d, x)
        | ~None_vt() => ~1
    ): NodeRef
    val ok_task_node = node_is_kind(d, n_task, KTask)
    val () = doc_toggle_task(d, n_task)
    val mark_pos = doc_line_start(d, 5) + 3
    val ok_task_toggle = byte_at_is(d, mark_pos, 120)
    val () = pending_work_publish(doc_free(d))
    val ok = ok_h0 andalso ok_fold andalso ok_unfold andalso ok_task_node andalso ok_task_toggle
    val () = println!(
        "event=visual_fold heading=",
        ok_h0,
        " folded=",
        ok_fold,
        " unfolded=",
        ok_unfold,
        " task_node=",
        ok_task_node,
        " task_toggle=",
        ok_task_toggle
    )
in
    test_miss(ok)
end

fun repeat_words{n:nat} .<n>. (left: int(n), b: &Buf >> _): void =
    if left = 0 then
        ()
    else let
        val () = buffer_append_string(b, "office İŞ بسم الله 123 ")
    in
        repeat_words(left - 1, b)
    end

fun repeat_words_checked(count: int, b: &Buf >> Buf): void = let
    val n = airlock_int(count)
in
    if n >= 0 then
        repeat_words(n, b)
    else let
        val () = println!("event=test_fixture status=rejected reason=negative_count")
    in
        anth_die_void()
    end
end

fun wrap_scale(f: !Font, r: !Rend, words: int): Nat = let
    var d: Doc = doc_open()
    var source = buf_make(256)
    val () = repeat_words_checked(words, source)
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val () = visual_layout_prepare(f, r, d, 240, ViewEdit)
    val count = doc_visual_line_rows(d, 0)
    val () = work_publish(font_tally_take(f))
    val calls = performance_value(PERF_SHAPE_CALLS)
    val limit = g0int2uint_int_ullint((count * 2) + 2)
    val errors = snapshot(d) + test_miss(calls <= limit)
    val () = println!(
        "event=wrap_scale words=",
        words,
        " rows=",
        count,
        " shapes=",
        calls,
        " limit=",
        limit
    )
    val () = font_work_publish(f)
    val () = performance_enable(0)
    val () = pending_work_publish(doc_free(d))
in
    errors
end

fun clip_pixels{c,n,i:nat} .<n>. (left: int(n), pixels: !BufN(c), i: int(i), acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val x = i % 128
        val y = 127 - (i / 128)
        val white =
            if 4 * i + 3 <= bufn_capacity(pixels) then
                ieq(bufn_get(pixels, 4 * i), 255)
                    andalso ieq(bufn_get(pixels, 4 * i + 1), 255)
                    andalso ieq(bufn_get(pixels, 4 * i + 2), 255)
            else
                false
        val inside = ige(x, 16) andalso ilt(x, 80) andalso ige(y, 32) andalso ilt(y, 96)
        val error = test_miss(white = inside)
    in
        clip_pixels(left - 1, pixels, i + 1, acc + error)
    end

fun nested_clips(r: !Rend): Nat = let
    val () = rend_begin(r, 128, 128)
    val (pf_clip | outer) = rend_clip_push(r, 16, 32, 64, 64)
    val (pf_whole | parent) = rend_clip_push(r, 0, 0, 128, 128)
    val () = rend_rect(r, 0, 0, 128, 128, 0xFFFFFFFFu)
    val () = rend_clip_pop(pf_whole | r, parent)
    val (pf_beside | parent) = rend_clip_push(r, 0, 0, 8, 8)
    val () = rend_rect(r, 0, 0, 128, 128, 0xFF0000FFu)
    val () = rend_clip_pop(pf_beside | r, parent)
    val () = rend_clip_pop(pf_clip | r, outer)
    val () = rend_rect(r, 0, 0, 8, 8, 0x00FF00FFu)
    val () = rend_flush(r)
    val pixels = bufn_make(65536)
    val () = frame_pixels_read(r, 0, 0, 128, 128, pixels)
    val errors = clip_pixels(16384, pixels, 0, 0)
    val restored = ieq(bufn_get(pixels, 65024), 0) andalso ieq(bufn_get(pixels, 65025), 255)
    val () = bufn_free(pixels)
in
    (errors + test_miss(restored))
end

(* White under quads with fractional edges that cross a clip on every side; the red ones beside it
   end or start less than half a pixel inside its edge, so they cover no pixel of it. *)
fun clip_fraction_edges(r: !Rend): Nat = let
    val () = rend_begin(r, 128, 128)
    val (pf_clip | outer) = rend_clip_push(r, 16, 32, 64, 64)
    val white = 0xFFFFFFFFu
    val red = 0xFF0000FFu
    val z = 0.0
    val () = rend_quad_pixels(r, tex_none(), ShadeSolid, 10.25, 20.5, 80.5, 80.0, z, z, z, z, white)
    val () = rend_quad_pixels(r, tex_none(), ShadeSolid, 79.6, 20.5, 30.0, 80.0, z, z, z, z, red)
    val () = rend_quad_pixels(r, tex_none(), ShadeSolid, 2.0, 40.0, 14.4, 20.0, z, z, z, z, red)
    val () = rend_quad_pixels(r, tex_none(), ShadeSolid, 20.0, 95.7, 20.0, 9.0, z, z, z, z, red)
    val () = rend_clip_pop(pf_clip | r, outer)
    val () = rend_rect(r, 0, 0, 8, 8, 0x00FF00FFu)
    val () = rend_flush(r)
    val pixels = bufn_make(65536)
    val () = frame_pixels_read(r, 0, 0, 128, 128, pixels)
    val errors = clip_pixels(16384, pixels, 0, 0)
    val restored = ieq(bufn_get(pixels, 65024), 0) andalso ieq(bufn_get(pixels, 65025), 255)
    val () = bufn_free(pixels)
in
    errors + test_miss(restored)
end

(* The draw calls of clips_share_batch: up to the first flush, and up to the second. The processor paints
   when the frame is asked for, so a flush is none. *)
#if defined(ANTHRACITE_GFX_CPU)
#then
#define CALLS_SHARED 0ULL
#define CALLS_CUT 0ULL
#else
#define CALLS_SHARED 1ULL
#define CALLS_CUT 3ULL

#endif
(* Quads inside their clips wait for one draw call, and one of a single colour on whole pixels does
   too when a clip cuts it; a gradient a clip cuts is drawn under the scissor, so the quad after it
   beside that clip takes a draw call of its own. *)
fun clips_share_batch(r: !Rend): Nat = let
    val white = 0xFFFFFFFFu
    val () = performance_enable(1)
    val () = rend_begin(r, 128, 128)
    val () = performance_reset()
    val (pf_first | outer) = rend_clip_push(r, 0, 0, 32, 32)
    val () = rend_rect(r, 0, 0, 32, 32, white)
    val () = rend_clip_pop(pf_first | r, outer)
    val (pf_second | outer) = rend_clip_push(r, 40, 0, 32, 32)
    val () = rend_rect(r, 44, 4, 8, 8, white)
    val () = rend_rect(r, 0, 40, 8, 8, white)
    val () = rend_rect(r, 44, 4, 80, 8, white)
    val () = rend_clip_pop(pf_second | r, outer)
    val () = rend_rect(r, 80, 80, 8, 8, white)
    val () = rend_flush(r)
    val shared = performance_value(PERF_GL_FLUSH_CALLS)
    val (pf_cut | outer) = rend_clip_push(r, 40, 0, 32, 32)
    val () = rend_rect_grad(r, 44, 4, 80, 8, white, 0x000000FFu)
    val () = rend_clip_pop(pf_cut | r, outer)
    val () = rend_rect(r, 80, 80, 8, 8, white)
    val () = rend_flush(r)
    val cut = performance_value(PERF_GL_FLUSH_CALLS)
    val () = performance_enable(0)
    val () = println!("event=clip_batches shared=", shared, " cut=", cut)
in
    test_miss(shared = CALLS_SHARED) + test_miss(cut = CALLS_CUT)
end

(* A report as a number: 1 the refusal that names reason and line, 10 the negative position ~3 of a
   row record, 100 the broken record at word 0, 1000 any other. *)
fun report_code(report: WorkReport, reason: string, line: int): Nat =
    case+ report of
    | ~ReportShapedRefused(why, at) =>
        if why = reason andalso ieq(at, line) then
            1
        else
            1000
    | ~ReportWrapKeptOneRow() => 1000
    | ~ReportWrapStoredUnwrapped() => 1000
    | ~ReportRowsFull() => 1000
    | ~ReportBrokenRow(v) => if ieq(v, ~3) then 10 else 1000
    | ~ReportBrokenRecord(word) => if ieq(word, 0) then 100 else 1000
    | ~ReportOverSettled(_) => 1000
    | ~ReportLineOutsideTable(_) => 1000
    | ~ReportNegativePosition(_, _) => 1000
    | ~ReportSpanShaping(_, _, _, _, _) => 1000
    | ~ReportSpanCoverage(_) => 1000
    | ~ReportSpanCoverageNone() => 1000
    | ~ReportFont(what) => let
            val () = work_font_report_free(what)
        in
            1000
        end
    | ~ReportTableFault(_) => 1000
    | ~ReportFaceTableDropped(_, _) => 1000
    | ~ReportInertLookups(_) => 1000
    | ~ReportTableRejected(_, _, _, _) => 1000
    | ~ReportParseNodeLimit() => 1000
    | ~ReportParseTextRange() => 1000
    | ~ReportParseStartOutside(_, _) => 1000
    | ~ReportLinesOutsideCapacity() => 1000
    | ~ReportLayoutBeyond(_) => 1000
    | ~ReportLayoutValue(_, _, _) => 1000
    | ~ReportLayoutBeyondInt(_, _) => 1000
    | ~ReportLayoutDirtyPastEnd(_, _) => 1000
    | ~ReportStoredValue(_, _, _) => 1000

fun refusal_is(report: WorkReport, reason: string, line: int): bool =
    ieq(report_code(report, reason, line), 1)

fun no_reports(reports: WorkReports): bool =
    case+ reports of
    | ~WorkReportsNil() => true
    | ~WorkReportsCons(report, rest) => let
            val () = work_reports_free(WorkReportsCons(report, rest))
        in
            false
        end

(* The list holds one report, which names reason and line. *)
fun one_refusal(reports: WorkReports, reason: string, line: int): bool =
    case+ reports of
    | ~WorkReportsNil() => false
    | ~WorkReportsCons(report, rest) => let
            val named = refusal_is(report, reason, line)
            val alone = no_reports(rest)
        in
            named andalso alone
        end

(* A paint that stopped with status gives the row of line 7 no width and is reported once. *)
fun stopped_paint(f: !Font, status: FontRunStatus, reason: string): Nat = let
    val width = visual_painted_width(f, status, 7, 640)
    val named = one_refusal(font_reports_take(f), reason, 7)
in
    test_miss(ieq(width, 0) andalso named)
end

(* A finished paint covers its pixels (640 and 641 units of 1/64) and reports nothing. *)
fun painted_widths(f: !Font): Nat = let
    val () = font_work_publish(f)
    val whole = visual_painted_width(f, FontRunReady(), 7, 640)
    val part = visual_painted_width(f, FontRunReady(), 7, 641)
    val quiet = no_reports(font_reports_take(f))
in
    test_miss(ieq(whole, 10) andalso ieq(part, 11) andalso quiet)
        + stopped_paint(f, FontRunFace(), "paint_face")
        + stopped_paint(f, FontRunScale(), "paint_scale")
        + stopped_paint(f, FontRunOverflow(), "paint_overflow")
        + stopped_paint(f, FontRunRaster(), "paint_raster")
        + stopped_paint(f, FontRunGraph(), "paint_graph")
end

fun warm_layout(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val source = bytes("plain text\n")
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    var cache: Cache = cache_empty()
    val vault = buf_make(0)
    val first = test_prepare(f, d, cache, r, vault, 24, 240, ViewRead)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val second = test_prepare(f, d, cache, r, vault, 24, 240, ViewRead)
    val () = font_work_publish(f)
    val hit =
        ieq(first, second)
            andalso performance_value(PERF_MEDIA_INDEX_BUILDS) = 0ULL
            andalso performance_value(PERF_VISUAL_INDEX_BUILDS) = 0ULL
            andalso performance_value(PERF_LAYOUT_BUILDS) = 0ULL
            andalso performance_value(PERF_WRAP_BUILDS) = 0ULL
    val () = doc_insert_buf(d, source)
    val () = doc_work_publish(d)
    val () = font_work_publish(f)
    val () = performance_reset()
    val changed = test_prepare(f, d, cache, r, vault, 24, 240, ViewRead)
    val () = font_work_publish(f)
    val invalidated =
        performance_value(PERF_MEDIA_INDEX_BUILDS) = 1ULL
            andalso performance_value(PERF_VISUAL_INDEX_BUILDS) = 1ULL
    val () = font_work_publish(f)
    val () = performance_enable(0)
    val () = buf_free(source)
    val () = buf_free(vault)
    val () = pending_work_publish(cache_free(cache))
    val () = pending_work_publish(doc_free(d))
in
    test_miss(hit andalso invalidated)
end

fun evict_font_cache{n:nat} .<n>. (left: int(n), f: !Font, i: int): void =
    if left = 0 then
        ()
    else let
        var source = buf_make(32)
        val () = buffer_append_string(source, "eviction ")
        val () = buf_push(source, test_byte(CHAR_UPPER_A + (i / 16)))
        val () = buf_push(source, test_byte(CHAR_UPPER_A + (i % 16)))
        val length = buf_len(source)
        val read = font_text_open(font_text_width(f, source, length))
        val width =
            case+ read.issue of
            | FontTextReady() => read.value
            | FontTextInactive() => ~1
            | FontTextFailed() => ~1
        val () = buf_free(source)
    in
        evict_font_cache(left - 1, f, i + 1)
    end

fun owned_row_plans(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val source = bytes("Türkçe **metin** بسم الله الرحمن الرحيم\nikinci satır\n")
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val () = doc_set_caret_move(d, 0)
    val () = visual_layout_prepare(f, r, d, 240, ViewRead)
    val height = doc_layout_mode(f, d, 24, On, 320)
    var scratch: Buf = buf_make(256)
    val () = rend_begin(r, 640, 480)
    val dlen1 = doc_text_len(d)
    val first = visual_draw_slice(f, r, d, 0, dlen1, test_place(), 0xFFFFFFFFu, scratch)
    val () = evict_font_cache(256, f, 0)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val dlen2 = doc_text_len(d)
    val second = visual_draw_slice(f, r, d, 0, dlen2, test_place(), 0xFFFFFFFFu, scratch)
    val at = visual_click_source(f, d, 20, 20, 20, 20, 0LL, scratch)
    val point = visual_caret_point(f, d, 20, 20, 0LL, scratch)
    val () = work_publish(font_tally_take(f))
    val shared = performance_value(PERF_SHAPE_CALLS) = 0ULL andalso ieq(first, second)
    val calls = performance_value(PERF_SHAPE_CALLS)
    val () = println!("event=owned_row_plans first=", first, " second=", second, " shapes=", calls)
    val () = font_work_publish(f)
    val () = performance_enable(0)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
in
    test_miss(shared)
end

(* A strong slice is drawn once, with its emboldened glyphs, and keeps the regular width, so layout is unchanged. *)
fun strong_one_pass(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val source = bytes("kalın metin\n")
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val () = doc_set_caret_move(d, 0)
    val () = visual_layout_prepare(f, r, d, 240, ViewRead)
    val height = doc_layout_mode(f, d, 24, On, 320)
    var scratch: Buf = buf_make(256)
    val () = rend_begin(r, 640, 480)
    val dlen = doc_text_len(d)
    val warm = visual_draw_slice(f, r, d, 0, dlen, test_place(), 0xFFFFFFFFu, scratch)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val plain = visual_draw_slice(f, r, d, 0, dlen, test_place(), 0xFFFFFFFFu, scratch)
    val plain_quads = performance_value(PERF_GL_QUADS)
    val () = font_work_publish(f)
    val () = performance_reset()
    val strong =
        visual_draw_styled(f, r, d, 0, dlen, test_place(), FaceStrong(), 0xFFFFFFFFu, scratch)
    val strong_quads = performance_value(PERF_GL_QUADS)
    val () = println!("event=strong_one_pass plain=", plain_quads, " strong=", strong_quads)
    val () = font_work_publish(f)
    val () = performance_enable(0)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
in
    test_miss(plain_quads > 0ULL andalso strong_quads = plain_quads andalso ieq(plain, strong))
end

fun rtl_row_plans{n,i:nat | i + n <= VISUAL_ROW_MAX_S} .<n>. (
    left: int(n),
    f: !Font,
    rows: !VisualRows,
    index: int(i),
    scratch: &Buf >> _,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else let
        val @(row_ok, row) = visual_rows_at(rows, index)
        val+ VisualRows(t, m, l, data, count, key, plans) = rows
        val hit = visual_plan_query(f, rows, index, 20, QueryCaret(0), scratch)
        val layout = visual_plans_take(plans, index)
        val errors = (
            case+ layout of
            | ~None_vt() => 1
            | ~Some_vt(layout) => let
                    val correct =
                        row_ok
                            andalso (ieq(row.line, 1)
                                orelse (ieq(font_span_direction(layout), 1)
                                    andalso ieq(hit.base, 20 + ((key.width) - (row.width)))))
                    val () = visual_plans_put(plans, index, layout)
                in
                    test_miss(correct)
                end
        ): Nat
    in
        rtl_row_plans(left - 1, f, rows, index + 1, scratch, acc + errors)
    end

fun rtl_checked(count: RowCount, f: !Font, rows: !VisualRows, scratch: &Buf >> Buf): Nat =
    rtl_row_plans(count, f, rows, 0, scratch, 0)

fun paragraph_bidi_rows(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val source = bytes("ببب 123 456 789 123\n")
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var scratch: Buf = buf_make(256)
    val () = visual_layout_prepare(f, r, d, 40, ViewRead)
    val state = doc_visual_take(d)
    val errors = (
        case+ state of
        | None_vt() => 1
        | Some_vt(rows) => let
                val+ VisualRows(t, m, l, data, count, key, plans) = rows
            in
                test_miss(count > 2) + rtl_checked(count, f, rows, scratch)
            end
    ): Nat
    val () = doc_visual_put(d, state)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(scratch)
in
    errors
end

(* Hanging indent: the rows of one line, the first at the column edge, every later one `hang`
   after it and no wider than the view minus that hang. *)
fun hang_rows{n:nat} .<n>. (left: int(n), rows: !VisualRows, i: Nat, hang: int, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val @(ok, row) = visual_rows_at(rows, i)
        val+ VisualRows(t, m, l, data, count, key, plans) = rows
        val indent = (if ieq(row.ordinal, 0) then 0 else hang): int
        val fits = ile((row.width) + (row.indent), key.width)
        val correct = ok andalso ieq(row.indent, indent) andalso fits
        val () =
            if correct then
                ()
            else
                println!(
                    "event=hanging_indent status=failed row=",
                    i,
                    " ordinal=",
                    row.ordinal,
                    " indent=",
                    row.indent,
                    " expected=",
                    indent,
                    " width=",
                    row.width
                )
    in
        hang_rows(left - 1, rows, i + 1, hang, acc + test_miss(correct))
    end

(* Line `line` wraps (two rows or more) and its rows hang by `hang`. *)
fun line_hangs(rows: !VisualRows, line: DocLineCount, hang: int): Nat = let
    val @{found = ok_first, at = first} = visual_rows_first(rows, line)
    val @{found = ok_count, at = count} = visual_rows_count(rows, line)
    val n = airlock_int(count)
in
    if n < 2 then let
        val () = println!("event=hanging_indent status=failed reason=no_wrap line=", line)
    in
        1
    end else if ok_first andalso ok_count then
        hang_rows(n, rows, first, hang, 0)
    else let
        val () = println!("event=hanging_indent status=failed reason=no_wrap line=", line)
    in
        1
    end
end

(* The hang of a line: the indent of its second row (0 when it has none). *)
fun second_row(rows: !VisualRows, line: DocLineCount): VisualRow = let
    val @{found = ok_first, at = first} = visual_rows_first(rows, line)
    val @(ok, row) = visual_rows_at(rows, first + 1)
in
    row
end

(* A continuation row starts at the column plus its indent: the caret at its first byte is
   there, a click just right of that point lands on that byte, and the indent is the width of
   the line's leading blanks (the caret after them on the first row, within the rounding of
   one pixel). *)
fun hang_points{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    row: VisualRow,
    blanks: DocPos,
    scratch: &Buf >> _
): Nat = let
    val colx = 20
    val start = visual_offset_point(f, d, row.start, colx, 20, 0LL, scratch)
    val after = visual_offset_point(f, d, blanks, colx, 20, 0LL, scratch)
    val () = font_work_publish(f)
    val hit = visual_click_source(f, d, min(start.x + 1, 640), start.y + 2, colx, 20, 0LL, scratch)
    val () = println!(
        "event=hanging_indent_points indent=",
        row.indent,
        " row_x=",
        start.x,
        " blank_x=",
        after.x,
        " click=",
        hit,
        " start=",
        row.start
    )
in
    test_miss(igt(row.indent, 0))
        + test_miss(ieq(start.x, colx + (row.indent)))
        + test_miss(ile(abs((after.x) - (start.x)), 1))
        + test_miss(ieq(hit, row.start))
end

fun hanging_checks{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), scratch: &Buf >> _): Nat = let
    val state = doc_visual_take(d)
    val result = (
        case+ state of
        | None_vt() => @(
                1,
                @{
                    start = 0,
                    finish = 0,
                    width = 0,
                    line = 0,
                    ordinal = 0,
                    px = 0,
                    height = 0,
                    ascent = 0,
                    top = 0,
                    indent = 0
                }
            )
        | Some_vt(rows) => let
                val spaces = second_row(rows, 0)
                val tabs = second_row(rows, 1)
                val errors =
                    line_hangs(rows, 0, spaces.indent)
                        + line_hangs(rows, 1, tabs.indent)
                        + line_hangs(rows, 2, 0)
                        + line_hangs(rows, 3, 0)
                        + test_miss(igt(tabs.indent, 0))
            in
                @(errors, spaces)
            end
    ): @(Nat, VisualRow)
    val () = doc_visual_put(d, state)
in
    result.0 + hang_points(f, d, result.1, 8, scratch)
end

(* Lines that start with eight spaces and with two tabs hang their continuation rows; a line
   without blanks and one whose blanks take half the width or more do not. *)
fun hanging_indent(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val source = bytes(
        "        sekiz boşlukla başlayan uzun bir satır sarıldığında alt satırları aynı girintiden başlar\n\t\tiki sekmeyle başlayan uzun bir satır da sarıldığında girintisini korur ve hizalı kalır\ngirintisiz uzun bir satır sarıldığında alt satırları sütunun sol kenarından başlar her zaman\n                                                            çok uzun girinti yarı genişliği aşınca asılı girinti uygulanmaz ve satır soldan sarılır\n"
    )
    val length = buf_len(source)
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    val () = doc_set_caret_move(d, 0)
    val () = visual_layout_prepare(f, r, d, 240, ViewEdit)
    val height = doc_layout_mode(f, d, 24, Off, 240)
    var scratch: Buf = buf_make(256)
    val errors = hanging_checks(f, d, scratch)
    val () = println!("event=hanging_indent errors=", errors)
    val () = buf_free(scratch)
    val () = pending_work_publish(doc_free(d))
in
    errors
end

fun embed_fixture_fill{n:nat} .<n>. (
    left: int(n),
    child: &Buf >> _,
    parent: &Buf >> _,
    i: int
): void =
    if left = 0 then
        ()
    else let
        val () = repeat_words_checked((i + 1) * 4, child)
        val () = buffer_append_string(child, " ^")
        val () = buf_push(child, test_byte(CHAR_LOWER_A + i))
        val () = buffer_append_string(child, "\n\n")
        val () = buffer_append_string(parent, "![[child#^")
        val () = buf_push(parent, test_byte(CHAR_LOWER_A + i))
        val () = buffer_append_string(parent, "]]\n")
    in
        embed_fixture_fill(left - 1, child, parent, i + 1)
    end

fun embed_heights{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    small: &int >> _,
    large: &int >> _,
    acc: int
): int =
    if i >= n then
        acc
    else let
        val embedded = is_kind(doc_node_kind_at(d, i), KEmbed)
        val height = test_node_height(d, i)
        val () =
            if embedded then (
                small := min(small, height);
                large := max(large, height)
            ) else
                ()
    in
        embed_heights(d, n, i + 1, small, large, acc + ((if embedded then 1 else 0): int))
    end

fun embed_heights_all{nD1,tD1:nat}(d: !DocOf(nD1, tD1), small: &int >> _, large: &int >> _): int =
    embed_heights(d, doc_node_count(d), 0, small, large, 0)

fun embed_file_cache(cache: !Cache): int = let
    val stats = cache_embed_stats(cache)
in
    stats.documents
end

fun first_embed_byte{n:nat}(list: !EmbedList(n)): int =
    case+ list of
    | EmbedNil() => ~1
    | EmbedCons(p, mtime, d, w, h, rest) => (
            case+ text_ix(doc_text_len(d), 0) of
            | @{found = false, at = _} => ~1
            | @{found = true, at = q} => doc_byte_at(d, q)
        )

fun cached_first_byte(cache: !Cache): int = first_embed_byte(cache.embeds)

fun embed_reload{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    root: !Buf,
    expected: int
): Nat = let
    val () = font_work_publish(f)
    val () = performance_reset()
    val height = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    val first = cached_first_byte(cache)
    val () = font_work_publish(f)
in
    test_miss(performance_value(PERF_DOCUMENT_LOADS) = 1ULL andalso ieq(first, expected))
end

(* The first byte of the file text; an empty text has none, and the refresh checks then fail. *)
fun first_byte_in{c:nat}(source: !BufN(c), v: int): void =
    if bufn_len(source) >= 1 then
        bufn_set(source, 0, test_byte(v))
    else
        ()

fun first_byte_put(source: &Buf >> _, v: int): void = let
    val () = buf_index_var(source)
    val () = first_byte_in(source, v)
in
    buf_unindex_var(source)
end

fun embed_refresh{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    root: !Buf,
    path: !Buf,
    source: &Buf >> _
): Nat = let
    val length = buf_len(source)
    val () = first_byte_put(source, CHAR_UPPER_A)
    val wrote = fs_write_buf(buf_cstr(path), source, length)
    val physical = embed_reload(f, r, d, cache, root, CHAR_UPPER_A)
    val shadow = vfs_path_of(buf_cstr(path))
    val () = first_byte_put(source, CHAR_UPPER_A + 1)
    val wrote_shadow = fs_write_buf(buf_cstr(shadow), source, length)
    val redirected = embed_reload(f, r, d, cache, root, CHAR_UPPER_A + 1)
    val removed = fs_unlink(buf_cstr(shadow))
    val restored = embed_reload(f, r, d, cache, root, CHAR_UPPER_A)
    val () = buf_free(shadow)
in
    physical
        + redirected
        + restored
        + test_miss(ieq(wrote, 1) andalso ieq(wrote_shadow, 1) andalso ieq(removed, 0))
end

fun populate_views{nD1,tD1:nat}{n,k:nat | n + k <= 1000} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    root: !Buf,
    i: int(k)
): void =
    if left = 0 then
        ()
    else let
        val height = test_prepare(f, d, cache, r, root, 24, 340 + 7 * i, ViewRead)
    in
        populate_views(left - 1, f, r, d, cache, root, i + 1)
    end

fun embed_widths{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    root: !Buf
): Nat = let
    val narrow = test_prepare(f, d, cache, r, root, 24, 240, ViewRead)
    val wide = test_prepare(f, d, cache, r, root, 24, 480, ViewRead)
    val () = font_work_publish(f)
    val () = performance_reset()
    val restored = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    val () = font_work_publish(f)
    val reused =
        performance_value(PERF_DOCUMENT_LOADS) = 0ULL
            andalso performance_value(PERF_WRAP_BUILDS) = 1ULL
    val () = populate_views(20, f, r, d, cache, root, 0)
    val stats = cache_embed_stats(cache)
    val bounded =
        ieq(stats.documents, 1)
            andalso ieq(stats.views, 128)
            andalso ieq(stats.pending, 0)
            andalso stats.viewBytes <= 67108864LL
    val () = println!("event=embed_views width_reused=", reused, " bounded=", bounded)
in
    test_miss(reused andalso bounded andalso igt(narrow, wide))
end

fun embed_fixture_test(f: !Font, r: !Rend, root: !Buf, path: !Buf): Nat = let
    var child = buf_make(256)
    var parent = buf_make(256)
    val () = embed_fixture_fill(7, child, parent, 0)
    val child_length = buf_len(child)
    val written = fs_write_buf(buf_cstr(path), child, child_length)
    var d: Doc = doc_open()
    val length = buf_len(parent)
    val () = doc_insert_buf(d, parent)
    val () = doc_work_publish(d)
    var cache: Cache = cache_empty()
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val total = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    val () = font_work_publish(f)
    val loaded =
        performance_value(PERF_DOCUMENT_LOADS) = 1ULL
            andalso performance_value(PERF_AST_PARSES) = 1ULL
    var small: int = SIGNED_INT_MAX_VALUE
    var large: int = 0
    val count = embed_heights_all(d, small, large)
    val files = embed_file_cache(cache)
    val ranged = ieq(count, 7) andalso igt(large, small) andalso ieq(files, 1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val warm = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    val () = font_work_publish(f)
    val reused = performance_value(PERF_DOCUMENT_LOADS) = 0ULL andalso ieq(total, warm)
    val no_layout =
        performance_value(PERF_WRAP_BUILDS) = 0ULL
            andalso performance_value(PERF_LAYOUT_BUILDS) = 0ULL
    val widths = embed_widths(f, r, d, cache, root)
    val refresh = embed_refresh(f, r, d, cache, root, path, child)
    val () = font_work_publish(f)
    val () = performance_enable(0)
    val () = pending_work_publish(cache_free(cache))
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(child)
    val () = buf_free(parent)
    val () = println!("event=embed_cache loaded=", loaded, " ranged=", ranged, " reused=", reused)
in
    widths
        + refresh
        + test_miss(ieq(written, 1) andalso loaded andalso ranged andalso reused andalso no_layout)
end

fun selection_parent_draw(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): void =
    case+ tabs of
    | TNil() => ()
    | TCons(d, path, title, scroll, rest) => let
            val () = rend_begin(r, 640, 480)
            val () = test_draw_doc(
                f,
                r,
                d,
                0,
                UI_TOPBAR_HEIGHT,
                640,
                480 - UI_TOPBAR_HEIGHT,
                0,
                font_line_h(f),
                root,
                cache,
                scratch,
                ViewRead
            )
        in
            rend_flush(r)
        end

(* The top of an embed on screen; ~1 when there is none. *)
typedef EmbedTop = [y:int | ~1 <= y; y < POINT_Y_MAX] int(y)

fun embed_top{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    wanted: int,
    i: int(i)
): EmbedTop =
    if i >= n then
        ~1
    else let
        val embedded = is_kind(doc_node_kind_at(d, i), KEmbed)
    in
        if embedded andalso ieq(wanted, 0) then
            (UI_TOPBAR_HEIGHT + test_node_y(d, i))
        else
            embed_top(d, n, if embedded then (wanted - 1) else wanted, i + 1)
    end

fun selection_top(tabs: !Tabs, wanted: int): EmbedTop =
    case+ tabs of
    | TNil() => ~1
    | TCons(d, p, t, s, rest) => embed_top(d, doc_node_count(d), wanted, 0)

fun first_embed{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i)
): NodeRefOf(n) =
    if i >= n then
        ~1
    else if is_kind(doc_node_kind_at(d, i), KEmbed) then
        i
    else
        first_embed(d, n, i + 1)

fun selection_x(f: !Font, r: !Rend, tabs: !Tabs): [x:nat | x <= TEXT_X_MAX(1)] int(x) =
    case+ tabs of
    | TNil() => 0
    | TCons(d, p, t, s, rest) => let
            val node = first_embed(d, doc_node_count(d), 0)
        in
            (
                if node < 0 then
                    0
                else let
                    val indent = embed_box_indent(f, r, d, node)
                in
                    embed_text_x(
                        f,
                        arith_add(
                            editor_colx(
                                f,
                                r,
                                0,
                                640,
                                @{view = ViewEdit(), columns = TEXT_COLUMNS_DEFAULT}
                            ),
                            indent
                        )
                    )
                end
            )
        end

fun selection_pixels{c,n,i:nat} .<n>. (
    left: int(n),
    pixels: !BufN(c),
    i: int(i),
    bottom: int,
    found: &int >> _,
    errors: Nat
): Nat =
    if left = 0 then
        errors
    else let
        val selected = is_selection_rgb(pixels, i)
        val y = 479 - (i / 640)
        val () = if selected then found := (found + 1) else ()
        val error = test_miss(not(selected andalso ige(y, bottom)))
    in
        selection_pixels(left - 1, pixels, i + 1, bottom, found, errors + error)
    end

fun selection_ink(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): Nat = let
    val () = selection_parent_draw(f, r, tabs, root, cache, scratch)
    val pixels = bufn_make(1228800)
    val () = frame_pixels_read(r, 0, 0, 640, 480, pixels)
    val bottom = selection_top(tabs, 1)
    var found: int = 0
    val errors = selection_pixels(307200, pixels, 0, bottom - 4, found, 0)
    val () = bufn_free(pixels)
in
    (errors + test_miss(igt(found, 0)))
end

fun selected_info_at{n:nat}(list: !SelectList(n)): Option_vt(EmbeddedSelection) =
    case+ list of
    | SelectNil() => None_vt()
    | SelectCons(info, path, rest) => Some_vt(info)

fun selected_view_exists{n:nat} .<n>. (views: !ViewList(n), info: EmbeddedSelection): bool =
    case+ views of
    | ViewNil() => false
    | ViewCons(p, s, state, rest) => let
            val matches =
                case+ state of
                | EmbedViewPending() => false
                | EmbedViewReady(key, g) =>
                    visual_key_context_matches(key, info.view)
                        andalso embedded_source_equal(s, info.source)
        in
            matches orelse selected_view_exists(rest, info)
        end

fun selected_view_pin(f: !Font, r: !Rend, tabs: !Tabs, root: !Buf, cache: &Cache >> _): Nat = let
    val () =
        case+ tabs of
        | TNil() => ()
        | TCons(d, p, t, s, rest) => populate_views(140, f, r, d, cache, root, 0)
    val info = selected_info_at(cache.selections)
    val found =
        case+ info of
        | ~None_vt() => false
        | ~Some_vt(selection) => selected_view_exists(cache.views, selection)
    val stats = cache_embed_stats(cache)
in
    test_miss(found andalso ieq(stats.views, 128) andalso stats.viewBytes <= 67108864LL)
end

fun selection_drag(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): Nat = let
    val top = selection_top(tabs, 0)
    val x = selection_x(f, r, tabs)
    val word = bytes("alpha")
    val width = font_width_buf(f, r, word, 5)
    val () = buf_free(word)
    val began = tabs_embed_select(
        f,
        r,
        tabs,
        0,
        x,
        top + 1,
        0,
        640,
        font_line_h(f),
        root,
        cache,
        scratch,
        Off
    )
    val candidate = not(cache_embed_selection_dragged(cache))
    val extended = tabs_embed_select(
        f,
        r,
        tabs,
        0,
        x + width,
        top + 1,
        0,
        640,
        font_line_h(f),
        root,
        cache,
        scratch,
        On
    )
    var clipboard: Buf = buf_make(0)
    val copied = cache_copy_embed_selection(cache, clipboard)
    val content = ieq(buf_len(clipboard), 5) andalso test_text_token_is(clipboard, 0, 5, "alpha")
    val pinned = selected_view_pin(f, r, tabs, root, cache)
    val dragged = cache_embed_selection_dragged(cache)
    val ink = selection_ink(f, r, tabs, root, cache, scratch)
    val returned = tabs_embed_select(
        f,
        r,
        tabs,
        0,
        x,
        top + 1,
        0,
        640,
        font_line_h(f),
        root,
        cache,
        scratch,
        On
    )
    val no_navigation = cache_embed_selection_dragged(cache)
    val () = cache_clear_embed_selection(cache)
    val cleared = not(cache_copy_embed_selection(cache, clipboard))
    val () = buf_free(clipboard)
    val () = println!(
        "event=embed_selection began=",
        began,
        " extended=",
        extended,
        " copy=",
        content,
        " ink=",
        ink,
        " cancel=",
        no_navigation
    )
in
    pinned
        + ink
        + test_miss(began
            andalso candidate
            andalso extended
            andalso copied
            andalso content
            andalso dragged
            andalso returned
            andalso no_navigation
            andalso cleared)
end

fun selected_to(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    x: CaretX,
    extend: Toggle
): bool = let
    val top = selection_top(tabs, 0)
    val lh = font_line_h(f)
in
    tabs_embed_select(f, r, tabs, 0, x, top + 1, 0, 640, lh, root, cache, scratch, extend)
end

fun word_width(f: !Font, r: !Rend, text: string): PxNat = let
    val word = bytes(text)
    val width = font_width_buf(f, r, word, buf_len(word))
    val () = buf_free(word)
in
    width
end

(* A selection that does not begin where its text does copies that text: "beta" of the child. *)
fun selection_middle(
    f: !Font,
    r: !Rend,
    tabs: !Tabs,
    root: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _
): Nat = let
    val x = selection_x(f, r, tabs)
    val began = selected_to(f, r, tabs, root, cache, scratch, x + word_width(f, r, "alpha "), Off)
    val width = word_width(f, r, "alpha beta")
    val extended = selected_to(f, r, tabs, root, cache, scratch, x + width, On)
    var clipboard: Buf = buf_make(0)
    val copied = cache_copy_embed_selection(cache, clipboard)
    val content = ieq(buf_len(clipboard), 4) andalso test_text_token_is(clipboard, 0, 4, "beta")
    val () = println!("event=embed_selection_middle copied=", copied, " bytes=", buf_len(clipboard))
    val () = buf_free(clipboard)
    val () = cache_clear_embed_selection(cache)
in
    test_miss(began andalso extended andalso copied andalso content)
end

fun embed_selection_fixture(f: !Font, r: !Rend, root: !Buf, path: !Buf): Nat = let
    val child = bytes("alpha beta gamma ^a\n")
    val length = buf_len(child)
    val written = fs_write_buf(buf_cstr(path), child, length)
    val () = buf_free(child)
    val parent = bytes("![[child#^a]]\n![[child#^a]]\n")
    val length = buf_len(parent)
    var document: Doc = doc_open()
    val () = doc_insert_buf(document, parent)
    val () = buf_free(parent)
    val tabs = TCons(document, buf_make(0), buf_make(0), 0LL, TNil())
    var cache: Cache = cache_empty()
    var scratch = buf_make(256)
    val () = selection_parent_draw(f, r, tabs, root, cache, scratch)
    val errors = selection_drag(f, r, tabs, root, cache, scratch)
    val middle = selection_middle(f, r, tabs, root, cache, scratch)
    val () = pending_work_publish(tabs_free(tabs))
    val () = pending_work_publish(cache_free(cache))
    val () = buf_free(scratch)
in
    (errors + middle + test_miss(ieq(written, 1)))
end

fun write_note(root: !Buf, name: string, text: string): Buf = let
    val path = need_path_in(buf_cstr(root), name)
    val source = bytes(text)
    val length = buf_len(source)
    val written = fs_write_buf(buf_cstr(path), source, length)
    val () = buf_free(source)
    val () = assertloc(ieq(written, 1))
in
    path
end

fun nested_embed_case(f: !Font, r: !Rend, root: !Buf, text: string, expected: int): Nat = let
    val source = bytes(text)
    val length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var cache: Cache = cache_empty()
    var scratch: Buf = buf_make(256)
    val () = font_work_publish(f)
    val () = performance_enable(1)
    val () = font_work_publish(f)
    val () = performance_reset()
    val height = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    val () = font_work_publish(f)
    val loaded = performance_value(PERF_DOCUMENT_LOADS) = g0int2uint_int_ullint(expected)
    val () = rend_begin(r, 640, 480)
    val () = test_draw_doc(
        f,
        r,
        d,
        0,
        UI_TOPBAR_HEIGHT,
        640,
        480 - UI_TOPBAR_HEIGHT,
        0,
        font_line_h(f),
        root,
        cache,
        scratch,
        ViewRead
    )
    val stats = cache_embed_stats(cache)
    val bounded =
        ieq(stats.documents, expected) andalso ieq(stats.pending, 0) andalso ilt(height, 5000)
    val () = font_work_publish(f)
    val () = performance_reset()
    val warm = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    val () = font_work_publish(f)
    val reused = performance_value(PERF_DOCUMENT_LOADS) = 0ULL
    val () = performance_enable(0)
    val () = pending_work_publish(cache_free(cache))
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(scratch)
    val () = println!(
        "event=nested_embeds expected=",
        expected,
        " loaded=",
        loaded,
        " bounded=",
        bounded,
        " reused=",
        reused
    )
in
    test_miss(loaded andalso bounded andalso reused)
end

fun depth_path(root: !Buf, index: int): Buf = let
    var path = need_path_in(buf_cstr(root), "depth-")
    val () = buf_push(path, test_byte(CHAR_UPPER_A + index))
    val () = buffer_append_string(path, ".md")
in
    path
end

fun write_depth_chain{n:nat} .<n>. (left: int(n), root: !Buf, index: int): void =
    if left = 0 then
        ()
    else let
        var source: Buf = buf_make(32)
        val path = depth_path(root, index)
        val () =
            if left = 1 then
                buffer_append_string(source, "bottom\n")
            else let
                val () = buffer_append_string(source, "![[depth-")
                val () = buf_push(source, test_byte(CHAR_UPPER_A + (index + 1)))
            in
                buffer_append_string(source, "]]\n")
            end
        val length = buf_len(source)
        val written = fs_write_buf(buf_cstr(path), source, length)
        val () = assertloc(ieq(written, 1))
        val () = buf_free(source)
        val () = buf_free(path)
    in
        write_depth_chain(left - 1, root, index + 1)
    end

fun remove_depth_chain{n:nat} .<n>. (left: int(n), root: !Buf, index: int, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val path = depth_path(root, index)
        val removed = fs_unlink(buf_cstr(path))
        val () = buf_free(path)
    in
        remove_depth_chain(left - 1, root, index + 1, acc + test_miss(ieq(removed, 0)))
    end

#include "support/test_clock.hats"
#include "workspace/embed_scheduler_cases.hats"
#include "workspace/embed_navigation_cases.hats"
#include "workspace/math_geometry_cases.hats"

fun nested_embeds(f: !Font, r: !Rend, root: !Buf): Nat = let
    val first = write_note(root, "cycle-a.md", "![[cycle-b]]\n")
    val second = write_note(root, "cycle-b.md", "![[cycle-a]]\n")
    val cycle = nested_embed_case(f, r, root, "![[cycle-a]]\n", 2)
    val self_path = write_note(root, "cycle-a.md", "![[cycle-a]]\n")
    val () = buf_free(self_path)
    val self = nested_embed_case(f, r, root, "![[cycle-a]]\n", 1)
    val missing = nested_embed_case(f, r, root, "![[missing-target]]\n", 0)
    val () = write_depth_chain(9, root, 0)
    val depth = nested_embed_case(f, r, root, "![[depth-A]]\n", 8)
    val removed = remove_depth_chain(9, root, 0, 0)
    val a = fs_unlink(buf_cstr(first))
    val b = fs_unlink(buf_cstr(second))
    val () = buf_free(first)
    val () = buf_free(second)
in
    cycle + self + missing + depth + removed + test_miss(ieq(a, 0) andalso ieq(b, 0))
end

(* A missing embed beside text, or of a list item holding only the embed, sits below the text
   rows of its line and the line step counts them. *)
fun embed_top_of{n,t:nat}(d: !DocOf(n, t), wanted: int): int =
    embed_top(d, doc_node_count(d), wanted, 0)

fun inline_embed_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val source = bytes("text ![[nope-a]]\n\n- ![[nope-b]]\n")
    val length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var cache: Cache = cache_empty()
    val lh = 24
    val height = test_prepare(f, d, cache, r, root, lh, 300, ViewRead)
    var small: int = SIGNED_INT_MAX_VALUE
    var large: int = 0
    val count = embed_heights_all(d, small, large)
    val inline_y = embed_top_of(d, 0)
    val block_y = embed_top_of(d, 1)
    val below = ige(inline_y - UI_TOPBAR_HEIGHT, test_line_y(d, 0) + lh)
    val inline_step = ige(test_line_step(d, 0), lh + large)
    val block_step =
        ige(test_line_step(d, 2), lh + small)
            andalso ieq(block_y - UI_TOPBAR_HEIGHT, test_line_y(d, 2) + lh)
    val () = pending_work_publish(cache_free(cache))
    val () = pending_work_publish(doc_free(d))
    val () = println!(
        "event=inline_embed below=",
        below,
        " inline_step=",
        inline_step,
        " block_step=",
        block_step
    )
in
    test_miss(ieq(count, 2) andalso below andalso inline_step andalso block_step)
end

fun covering_kind{nD1,tD1:nat}(d: !DocOf(nD1, tD1), y: PointY, k: NodeKind): bool = let
    val node = (
        case+ node_covering(d, y, 0, 0LL) of
          ~Some_vt(x) => x
        | ~None_vt() => ~1
    )
in
    node_is_kind(d, node, k)
end

(* The embed of a task item starts on the row below the box and the box's hit area stays on its
   own row; an embed outside a list stays on its line, and a later heading gets the section gap. *)
fun task_embed_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val source = bytes("- [ ] ![[nope-a]]\n![[nope-b]]\n# Baslik\n")
    val length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var cache: Cache = cache_empty()
    val lh = 24
    val height = test_prepare(f, d, cache, r, root, lh, 300, ViewRead)
    val listed = ieq(embed_top_of(d, 0) - UI_TOPBAR_HEIGHT, test_line_y(d, 0) + lh)
    val alone = ieq(embed_top_of(d, 1) - UI_TOPBAR_HEIGHT, test_line_y(d, 1))
    val middle = test_line_y(d, 0) + (lh / 2)
    val box_row = covering_kind(d, middle, KTask)
    val embed_row = covering_kind(d, middle + lh, KEmbed)
    val gap =
        igt(doc_heading_line_top_pad(2, KH1), doc_heading_top_pad_of(KH1))
            andalso ieq(doc_heading_line_top_pad(0, KH1), doc_heading_top_pad_of(KH1))
    val () = pending_work_publish(cache_free(cache))
    val () = pending_work_publish(doc_free(d))
    val () = println!(
        "event=task_embed listed=",
        listed,
        " alone=",
        alone,
        " box_row=",
        box_row,
        " embed_row=",
        embed_row,
        " heading_gap=",
        gap
    )
in
    test_miss(listed andalso alone andalso box_row andalso embed_row andalso gap)
end

(* The heights of the image nodes in order, into a, b and c (the first three). *)
fun image_heights{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    seen: int,
    a: &int >> _,
    b: &int >> _,
    c: &int >> _
): int =
    if i >= n then
        seen
    else if is_kind(doc_node_kind_at(d, i), KImage) then let
        val h = test_node_height(d, i)
        val () =
            if ieq(seen, 0) then
                a := h
            else if ieq(seen, 1) then
                b := h
            else if ieq(seen, 2) then
                c := h
            else
                ()
    in
        image_heights(d, n, i + 1, seen + 1, a, b, c)
    end else
        image_heights(d, n, i + 1, seen, a, b, c)

fun image_heights_all{nD1,tD1:nat}(
    d: !DocOf(nD1, tD1),
    a: &int >> _,
    b: &int >> _,
    c: &int >> _
): int = image_heights(d, doc_node_count(d), 0, 0, a, b, c)

(* One line of 600 code points wrapped at 25 columns (column width 0) with the largest document
   line height, 2^27: its step, 24 rows of 2^27 pixels, is past an int. The layout completes, the
   line step is the document coordinate 24 * 2^27, and the int height face rejects it (0). *)
fun llint_same(a: llint, b: llint): bool = a = b

fun push_letters{k:nat} .<k>. (b: &Buf >> _, k: int(k)): void =
    if k > 0 then let
        val () = buf_push(b, 97)
    in
        push_letters(b, k - 1)
    end else
        ()

fun letters{k:nat}(k: int(k)): Buf = let
    var b = buf_make(k)
    val () = push_letters(b, k)
in
    b
end

fun huge_line_case(f: !Font): Nat = let
    var d: Doc = doc_open()
    val b = letters(600)
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val h = doc_layout_mode(f, d, 134217728, Off, 0)
    val step = doc_line_extent(d, 0)
    val ok = llint_same(step, 3221225472LL) andalso ieq(h, 0)
    val () = println!("event=huge_line_case step=", step, " height=", h, " ok=", ok)
    val () = pending_work_publish(doc_free(d))
in
    test_miss(ok)
end

(* The row copied n times at the end of the table. *)
fun row_copies{n:nat} .<n>. (n: int(n), rows: &VisualRows >> _, row: VisualRow): bool =
    if n = 0 then
        true
    else if visual_rows_append(rows, row) then
        row_copies(n - 1, rows, row)
    else
        false

(* A row table that gives the one-byte line five rows: more than its bytes can fill, so layout
   rejects the count (beyond_line_bytes) and the line keeps the one row its text needs. *)
fun rows_beyond_bytes_case(f: !Font, r: !Rend): Nat = let
    var d: Doc = doc_open()
    val b = bytes("a")
    val () = doc_insert_buf(d, b)
    val () = buf_free(b)
    val () = visual_layout_prepare(f, r, d, 400, ViewEdit)
    val stored = (
        case+ doc_visual_take(d) of
        | ~None_vt() => false
        | ~Some_vt(rows0) => let
                var rows = rows0
                val @(found, row) = visual_rows_at(rows, 0)
                val copied = row_copies(4, rows, row)
                val () = visual_rows_close_line(rows, 1)
                val () = doc_visual_put(d, Some_vt(rows))
            in
                found andalso copied
            end
    ): bool
    val count = doc_visual_line_rows(d, 0)
    val within = doc_visual_line_rows_upto(d, 0, 5)
    val beyond = doc_visual_line_rows_upto(d, 0, 2)
    val _ = doc_layout_mode(f, d, 24, Off, 400)
    val step = test_line_step(d, 0)
    val ok =
        stored
            andalso ieq(count, 5)
            andalso ieq(within, 5)
            andalso ieq(beyond, 0)
            andalso ieq(step, 24)
    val () = println!(
        "event=rows_beyond_bytes count=",
        count,
        " within=",
        within,
        " beyond=",
        beyond,
        " step=",
        step,
        " ok=",
        ok
    )
    val () = pending_work_publish(doc_free(d))
in
    test_miss(ok)
end

fun reports_code{n:nat} .<n>. (reports: WorkReportList(n), sum: Nat): Nat =
    case+ reports of
    | ~WorkReportsNil() => sum
    | ~WorkReportsCons(report, rest) => reports_code(rest, sum + report_code(report, "", 0))

(* A one-row worker result whose word k is v: the lines it was recorded for, and the reports it
   gave (report_code, summed). *)
fun shaped_record{k:nat | k < 10}{w:int}(
    f: !Font,
    row: VisualRow,
    k: int(k),
    v: int(w)
): @(Nat, Nat) = let
    var out = buf_make(40)
    val () = row_words_append(out, row)
    val () = buf_index_var(out)
    val () = bufn_reserve(out, 40)
    val () = bufn_set32(out, k, v)
    val () = buf_unindex_var(out)
    var shaped = visual_shaped_make(1)
    val () = visual_shaped_add(f, shaped, 0, 0, out, 0, 1, None_vt())
    val count = visual_shaped_count(shaped)
    val () = visual_shaped_dispose(shaped)
    val () = buf_free(out)
in
    @(count, reports_code(font_reports_take(f), 0))
end

(* A worker's row record with a word that is no value of its field records nothing for the line and
   is reported (the font size 97 is one past ROW_PX_MAX); a negative position is named as well. *)
fun broken_record_case(f: !Font): Nat = let
    val () = font_work_publish(f)
    val text = bytes("a")
    val rows = visual_text_rows(f, text, 200)
    val () = buf_free(text)
    val @(found, row) = visual_rows_at(rows, 0)
    val () = visual_rows_dispose(rows)
    val () = font_work_publish(f)
    val @(whole, quiet) = shaped_record(f, row, 0, row.start)
    val @(sized, size_told) = shaped_record(f, row, 5, 97)
    val @(moved, start_told) = shaped_record(f, row, 0, ~3)
    val ok =
        found
            andalso ieq(whole, 1)
            andalso ieq(quiet, 0)
            andalso ieq(sized, 0)
            andalso ieq(size_told, 100)
            andalso ieq(moved, 0)
            andalso ieq(start_told, 110)
    val () = println!(
        "event=broken_record_case whole=",
        whole,
        " size=",
        size_told,
        " start=",
        start_told,
        " ok=",
        ok
    )
in
    test_miss(ok)
end

(* More lines settled than were pending leave the count as it is; a line past the table makes the
   table hold it. *)
fun over_settled_case(f: !Font): Nat = let
    val text = bytes("a")
    val rows = visual_text_rows(f, text, 200)
    val () = buf_free(text)
    val () = visual_rows_set_pending(rows, 2)
    val over = (
        case+ visual_rows_settle(rows, 2, 3) of
        | RowsSettled() => false
        | RowsOverSettled() => true
    ): bool
    val kept = visual_rows_pending(rows)
    val within = (
        case+ visual_rows_settle(rows, 2, 1) of
        | RowsSettled() => true
        | RowsOverSettled() => false
    ): bool
    val left = visual_rows_pending(rows)
    val () = visual_rows_close_line(rows, 5)
    val lines = visual_rows_lines(rows)
    val () = visual_rows_dispose(rows)
    val ok = over andalso ieq(kept, 2) andalso within andalso ieq(left, 1) andalso ieq(lines, 5)
    val () = println!(
        "event=over_settled_case kept=",
        kept,
        " left=",
        left,
        " lines=",
        lines,
        " ok=",
        ok
    )
in
    test_miss(ok)
end

(* The images a cache holds go with the renderer; here the renderer lives on, so it gets them back first. *)
fun images_given_back{n:nat} .<n>. (list: !TextList(n), r: !Rend): void =
    case+ list of
    | TextNil() => ()
    | TextCons(_, held, rest) => let
            val () = rend_tex_free(r, held.tex)
        in
            images_given_back(rest, r)
        end

fun cache_closed(cache: Cache, r: !Rend): void = let
    var c: Cache = cache
    val () = images_given_back(c.texts, r)
in
    pending_work_publish(cache_free(c))
end

(* A requested image side past PX_MAX (2^24) is rejected: the image keeps its natural height for
   that side (as with no height asked), a side within it is used as before. *)
fun image_request_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val path = need_path_in(buf_cstr(root), "big.png")
    val png = make_png()
    val length = buf_len(png)
    val written = fs_write_buf(buf_cstr(path), png, length)
    val () = buf_free(png)
    val source = bytes("![a|100x99999999](big.png)\n\n![b|100](big.png)\n\n![c|100x50](big.png)\n")
    val text_length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var cache: Cache = cache_empty()
    val height = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    var rejected: int = ~1
    var natural: int = ~2
    var asked: int = ~3
    val count = image_heights_all(d, rejected, natural, asked)
    val () = cache_closed(cache, r)
    val () = pending_work_publish(doc_free(d))
    val removed = fs_unlink(buf_cstr(path))
    val () = buf_free(path)
    val ok =
        ieq(written, 1)
            andalso ieq(count, 3)
            andalso ieq(rejected, natural)
            andalso igt(natural, 0)
            andalso ieq(asked, 50)
            andalso ieq(removed, 0)
    val () = println!(
        "event=image_request_reject rejected=",
        rejected,
        " natural=",
        natural,
        " asked=",
        asked,
        " ok=",
        ok
    )
in
    test_miss(ok)
end

(* A 24 bit BMP one pixel wide and two high. *)
fun tall_bmp(): Buf = let
    var digits = buf_make(0)
    val () =
        push_hex_row(digits, "424d3e0000000000000036000000280000000100000002000000010018000000")
    val () = push_hex_row(digits, "000008000000130b0000130b00000000000000000000ffffff0000000000")
in
    hex_file(digits, 62)
end

fun textures_count{n:nat} .<n>. (list: !TextList(n), acc: Nat): Nat =
    case+ list of
    | TextNil() => acc
    | TextCons(_, _, rest) => textures_count(rest, acc + 1)

fun texture_is_held{n:nat} .<n>. (list: !TextList(n), path: !Buf): bool =
    case+ list of
    | TextNil() => false
    | TextCons(p, _, rest) => buffer_equal_from(p, path, 0) orelse texture_is_held(rest, path)

(* A 24 bit BMP two pixels wide and one high. *)
fun wide_bmp(): Buf = let
    var digits = buf_make(0)
    val () =
        push_hex_row(digits, "424d3e0000000000000036000000280000000200000001000000010018000000")
    val () = push_hex_row(digits, "000008000000130b0000130b00000000000000000000ffffff0000000000")
in
    hex_file(digits, 62)
end

fun image_write(path: !Buf, image: Buf): int = let
    val length = buf_len(image)
    val written = fs_write_buf(buf_cstr(path), image, length)
    val () = buf_free(image)
in
    written
end

(* The height an image 100 wide gets in a frame of its own. *)
fun image_frame_height{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    root: !Buf
): int = let
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    (* why: the image's own height is read, not the document's *)
    val _ = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
    var first: int = ~1
    var second: int = ~1
    var third: int = ~1
    (* why: the note holds one image *)
    val _ = image_heights_all(d, first, second, third)
in
    first
end

(* An image whose file changes is loaded again, one whose file comes or goes too. *)
fun image_changed_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val path = need_path_in(buf_cstr(root), "shot.bmp")
    val source = bytes("![a|100](shot.bmp)\n")
    val length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var cache: Cache = cache_empty()
    val wrote_tall = image_write(path, tall_bmp())
    val tall = image_frame_height(f, r, d, cache, root)
    val same = image_frame_height(f, r, d, cache, root)
    val wrote_wide = image_write(path, wide_bmp())
    val wide = image_frame_height(f, r, d, cache, root)
    val held = textures_count(cache.texts, 0)
    val removed = fs_unlink(buf_cstr(path))
    val () = cache_closed(cache, r)
    val () = pending_work_publish(doc_free(d))
    val () = buf_free(path)
    val () =
        println!("event=image_changed tall=", tall, " same=", same, " wide=", wide, " held=", held)
in
    test_miss(ieq(wrote_tall, 1)
        andalso ieq(wrote_wide, 1)
        andalso ieq(removed, 0)
        andalso ieq(tall, 200)
        andalso ieq(same, 200)
        andalso ieq(wide, 50)
        andalso ieq(held, 1))
end

fun numbered_image(i: natLt(100)): Buf = let
    var name = buf_make(16)
    val () = buffer_append_string(name, "many-")
    val () = buf_push(name, 48 + nmod(ndiv(i, 10), 10))
    val () = buf_push(name, 48 + nmod(i, 10))
    val () = buffer_append_string(name, ".bmp")
in
    name
end

fun numbered_images_write{n:nat | n <= 100} .<n>. (root: !Buf, n: int(n), good: Nat): Nat =
    if n = 0 then
        good
    else let
        val name = numbered_image(n - 1)
        val path = need_path_in(buf_cstr(root), buf_cstr(name))
        val written = image_write(path, tall_bmp())
        val () = buf_free(path)
        val () = buf_free(name)
    in
        numbered_images_write(root, n - 1, good + ((if ieq(written, 1) then 1 else 0): Nat))
    end

fun numbered_images_remove{n:nat | n <= 100} .<n>. (root: !Buf, n: int(n)): void =
    if n = 0 then
        ()
    else let
        val name = numbered_image(n - 1)
        val path = need_path_in(buf_cstr(root), buf_cstr(name))
        (* why: the fixture directory is removed after the test, with anything left in it *)
        val _ = fs_unlink(buf_cstr(path))
        val () = buf_free(path)
        val () = buf_free(name)
    in
        numbered_images_remove(root, n - 1)
    end

(* A note of the images [i, i + n). *)
fun numbered_note{n,i:nat | i + n <= 100} .<n>. (text: &Buf >> _, n: int(n), i: int(i)): void =
    if n = 0 then
        ()
    else let
        val name = numbered_image(i)
        val () = buffer_append_string(text, "![a|10](")
        val () = buffer_append_all(text, name)
        val () = buffer_append_string(text, ")\n\n")
        val () = buf_free(name)
    in
        numbered_note(text, n - 1, i + 1)
    end

fun numbered_frame(f: !Font, r: !Rend, cache: &Cache >> _, root: !Buf, text: !Buf): void = let
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, text)
    val () = cache_work_begin(cache, test_now(), cache_work_quota_default())
    (* why: only the images the frame loaded are read *)
    val _ = test_prepare(f, d, cache, r, root, 24, 300, ViewRead)
in
    pending_work_publish(doc_free(d))
end

(* How many of the images [0, n) are held. *)
fun numbered_held{n:nat | n <= 100} .<n>. (cache: !Cache, root: !Buf, n: int(n), acc: Nat): Nat =
    if n = 0 then
        acc
    else let
        val name = numbered_image(n - 1)
        val path = need_path_in(buf_cstr(root), buf_cstr(name))
        val held = texture_is_held(cache.texts, path)
        val () = buf_free(path)
        val () = buf_free(name)
    in
        numbered_held(cache, root, n - 1, acc + ((if held then 1 else 0): Nat))
    end

(* A frame keeps every image it shows, past the limit too; the next frame that loads one frees the
   others down to 48, never its own, though they are the oldest. *)
fun image_limit_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val written = numbered_images_write(root, 61, 0)
    var cache: Cache = cache_empty()
    var many = buf_make(2048)
    val () = numbered_note(many, 60, 0)
    val () = numbered_frame(f, r, cache, root, many)
    val shown = textures_count(cache.texts, 0)
    var few = buf_make(512)
    val () = numbered_note(few, 10, 0)
    val () = numbered_note(few, 1, 60)
    val () = numbered_frame(f, r, cache, root, few)
    val left = textures_count(cache.texts, 0)
    val own = numbered_held(cache, root, 10, 0)
    val () = cache_closed(cache, r)
    val () = buf_free(many)
    val () = buf_free(few)
    val () = numbered_images_remove(root, 61)
    val () = println!("event=image_limit shown=", shown, " left=", left, " own=", own)
in
    test_miss(ieq(written, 61) andalso ieq(shown, 60) andalso ieq(left, 48) andalso ieq(own, 10))
end

(* An image twice as high as it is wide in a column PX_MAX wide: as wide as the column its height
   would be 2 * PX_MAX and is cut at PX_MAX; 100 wide it is 200 high. *)
fun image_past_bound_case(f: !Font, r: !Rend, root: !Buf): Nat = let
    val path = need_path_in(buf_cstr(root), "tall.bmp")
    val image = tall_bmp()
    val length = buf_len(image)
    val written = fs_write_buf(buf_cstr(path), image, length)
    val () = buf_free(image)
    val source = bytes("![a|16777216](tall.bmp)\n\n![b|100](tall.bmp)\n")
    val text_length = buf_len(source)
    var d: Doc = doc_open()
    val () = doc_insert_buf(d, source)
    val () = buf_free(source)
    var cache: Cache = cache_empty()
    val height = test_prepare(f, d, cache, r, root, 24, PX_MAX_VALUE, ViewRead)
    var cut: int = ~1
    var within: int = ~1
    var third: int = ~1
    val count = image_heights_all(d, cut, within, third)
    val () = cache_closed(cache, r)
    val () = pending_work_publish(doc_free(d))
    val removed = fs_unlink(buf_cstr(path))
    val () = buf_free(path)
    val () = println!("event=image_past_bound cut=", cut, " within=", within, " height=", height)
in
    test_miss(ieq(written, 1))
        + test_miss(ieq(count, 2))
        + test_miss(ieq(cut, PX_MAX_VALUE))
        + test_miss(ieq(within, 200))
        + test_miss(ieq(removed, 0))
end

fun embedded_documents(f: !Font, r: !Rend): Nat = let
    var root = buf_make(512)
    val created = selftest_fixture_open(root)
in
    if not(created) then let
        val () = buf_free(root)
    in
        1
    end else let
        val path = need_path_in(buf_cstr(root), "child.md")
        val errors =
            embed_fixture_test(f, r, root, path) + embed_selection_fixture(f, r, root, path)
        val nesting =
            nested_link_fixture(f, r, root)
                + unshaped_width_fixture(r)
                + indent_cut_fixture(f, r)
                + container_cut_fixture()
                + nested_embeds(f, r, root)
                + scheduler_fixture(f, r, root)
                + inline_embed_case(f, r, root)
                + task_embed_case(f, r, root)
                + image_request_case(f, r, root)
                + image_past_bound_case(f, r, root)
                + image_changed_case(f, r, root)
                + image_limit_case(f, r, root)
                + huge_line_case(f)
                + rows_beyond_bytes_case(f, r)
                + broken_record_case(f)
                + over_settled_case(f)
        val removed = fs_unlink(buf_cstr(path))
        val closed = fs_rmdir(buf_cstr(root))
        val () = buf_free(path)
        val () = buf_free(root)
    in
        nesting + (errors + test_miss(ieq(removed, 0) andalso ieq(closed, 0)))
    end
end

fun blue_y_span{c,n,i:nat} .<n>. (
    left: int(n),
    image: !BufN(c),
    i: int(i),
    min_y: &int >> _,
    max_y: &int >> _
): void =
    if left = 0 then
        ()
    else let
        val blue = is_selection_rgb(image, i)
        val y = 127 - (i / 128)
        val () =
            if blue then
                (min_y := min(min_y, y); max_y := max(max_y, y))
            else
                ()
    in
        blue_y_span(left - 1, image, i + 1, min_y, max_y)
    end

fun live_preview_heading_selection(f: !Font, r: !Rend): Nat = let
    val old_px = font_get_px(f)
    val () = font_set_px(f, 20)
    var d: Doc = doc_open()
    val s = "# Big Heading\nnormal **bold**\n"
    val () = (
        case+ strlen_of(s) of
        | ~StrlenFits(n) => doc_insert(d, c_str_ptr(s), n)
        | ~StrlenTooLong() => ()
    )
    val () = doc_set_cursor_active(d, On)
    val () = doc_set_caret_move(d, 15)
    val () = visual_layout_prepare(f, r, d, 720, ViewEdit)
    val lh = font_document_line_px(f, font_line_h(f))
    val h_tot = doc_layout_mode(f, d, lh, Off, 800)
    val state = doc_visual_take(d)
    val ok_live =
        case+ state of
        | None_vt() => false
        | Some_vt(rows) => let
                val @(ok0, r0) = visual_rows_at(rows, 0)
                val @(ok1, r1) = visual_rows_at(rows, 1)
                val+ VisualRows(t, m, l, dt, n, key, plans) = rows
            in
                ok0
                    andalso ok1
                    andalso igt(r0.px, key.px)
                    andalso igt(r0.height, key.height)
                    andalso igt(r0.top, 0)
                    andalso ieq(r1.px, key.px)
                    andalso ieq(r1.height, key.height)
                    andalso ieq(r1.top, 0)
                    andalso ilt(r0.finish - r0.start, 13)
                    andalso ige(r1.finish - r1.start, 15)
            end
    val () = doc_visual_put(d, state)
    val () = doc_set_cursor_active(d, Off)
    val () = visual_layout_prepare(f, r, d, 720, ViewEdit)
    val state2 = doc_visual_take(d)
    val ok_blur =
        case+ state2 of
        | None_vt() => false
        | Some_vt(rows) => let
                val @(ok1, r1) = visual_rows_at(rows, 1)
            in
                ok1 andalso ilt(r1.finish - r1.start, 15)
            end
    val () = doc_visual_put(d, state2)
    val () = visual_layout_prepare(f, r, d, 720, ViewRead)
    val _ = doc_layout_mode(f, d, lh, On, 800)
    val () = doc_set_caret_move(d, 0)
    val () = doc_set_caret_extend(d, 13)
    val () = rend_begin(r, 640, 480)
    var scratch = buf_make(256)
    val () = visual_draw_selection(f, r, d, 20, 20, 0LL, scratch)
    val () = buf_free(scratch)
    val () = rend_flush(r)
    val image = buf_make(WORD16_MODULUS)
    val () = frame_sample_read(r, 128, 128, image)
    var min_y: int = 128
    var max_y: int = ~1
    val pixels = buf_index_open(image)
    val () = blue_y_span(16384, pixels, 0, min_y, max_y)
    val () = bufn_free(pixels)
    val ok_sel_h = ige(max_y, min_y) andalso igt((max_y - min_y) + 1, lh)
    val () = pending_work_publish(doc_free(d))
    val () = font_set_px(f, old_px)
in
    test_miss(igt(h_tot, 0) andalso ok_live andalso ok_blur andalso ok_sel_h)
end

(* Visible-first wrapping: after the band is exact and background work drains,
   the rows must equal a full synchronous wrap of the same document. *)
fun same_row(a: VisualRow, b: VisualRow): bool =
    ieq(a.start, b.start)
        andalso ieq(a.finish, b.finish)
        andalso ieq(a.width, b.width)
        andalso ieq(a.line, b.line)
        andalso ieq(a.ordinal, b.ordinal)
        andalso ieq(a.px, b.px)
        andalso ieq(a.height, b.height)
        andalso ieq(a.ascent, b.ascent)
        andalso ieq(a.top, b.top)
        andalso ieq(a.indent, b.indent)

fun show_row(tag: string, r: VisualRow): void = let
    val () = print_string(tag)
    val () = print_int(r.start)
    val () = print_string(",")
    val () = print_int(r.finish)
    val () = print_string(" w=")
    val () = print_int(r.width)
    val () = print_string(" line=")
    val () = print_int(r.line)
    val () = print_string(" ord=")
    val () = print_int(r.ordinal)
    val () = print_string(" px=")
    val () = print_int(r.px)
    val () = print_string(" h=")
    val () = print_int(r.height)
    val () = print_string(" asc=")
    val () = print_int(r.ascent)
    val () = print_string(" top=")
    val () = print_int(r.top)
in
    print_newline()
end

fun same_rows{n:nat} .<n>. (left: int(n), a: !VisualRows, b: !VisualRows, i: Nat, acc: Nat): Nat =
    if left = 0 then
        acc
    else let
        val @(ok_a, ra) = visual_rows_at(a, i)
        val @(ok_b, rb) = visual_rows_at(b, i)
        val same = ok_a andalso ok_b andalso same_row(ra, rb)
        val () =
            if same orelse igt(i, 8) then
                ()
            else (
                show_row("event=visual_row_mismatch full=", ra);
                show_row("event=visual_row_mismatch deferred=", rb)
            )
    in
        same_rows(left - 1, a, b, i + 1, acc + test_miss(same))
    end

fun same_rows_checked(count: int, a: !VisualRows, b: !VisualRows): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then same_rows(n, a, b, 0, 0) else 1
end

fun compare_rows{x,y:bool}(a: !option_vt(VisualRows, x), b: !option_vt(VisualRows, y)): Nat =
    case+ a of
    | None_vt() => 1
    | Some_vt(ra) => (
            case+ b of
            | None_vt() => 1
            | Some_vt(rb) => let
                    val+ VisualRows(t1, m1, l1, d1, n1, k1, p1) = ra
                    val+ VisualRows(t2, m2, l2, d2, n2, k2, p2) = rb
                in
                    if ine(n1, n2) then
                        1
                    else
                        same_rows_checked(n1, ra, rb)
                end
        )

fun deferred_text(d: &Doc >> Doc, lines: int): void = let
    fun go{n:nat} .<n>. (left: int(n), d: &Doc >> Doc, i: int): void =
        if left = 0 then
            ()
        else let
            val s =
                if ieq(i % 7, 0) then
                    "## Başlık bölümü\n"
                else if ieq(i % 5, 0) then
                    "kısa satır\n"
                else if ieq(i % 3, 0) then
                    "\t    Girintili uzun bir paragraf satırı **kalın** sözcüklerle sarıldığında alt satırları aynı girintiden başlamalıdır ki işçi yolu da denensin.\n"
                else
                    "Uzun bir paragraf satırı **kalın** ve *eğik* sözcüklerle [[not|bağlantı]] içerir; sarma birden çok görsel satır üretmelidir ki karşılaştırma anlamlı olsun.\n"
            val () = (
                case+ strlen_of(s) of
                | ~StrlenFits(n) => doc_insert(d, c_str_ptr(s), n)
                | ~StrlenTooLong() => ()
            )
        in
            go(left - 1, d, i + 1)
        end
in
    (let
        val n = airlock_int(lines)
    in
        if n >= 0 then
            go(n, d, 0)
        else let
            val () = println!("event=test_fixture status=rejected reason=negative_count")
        in
            anth_die_void()
        end
    end)
end

staload "support/test_os_airlock.sats"

(* Background steps until nothing is pending; with workers the results arrive
   asynchronously, so each step yields 200 us (bounded: 25 000 steps = 5 s). *)
fun drain{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    view: VisualViewport,
    lh: PxSumNat
): Nat =
    if ile(visual_layout_pending(d), 0) then
        0
    else if left = 0 then
        1
    else let
        val _ = visual_layout_background(f, r, d, width, ViewRead, view, 1)
        val _ = doc_layout_mode(f, d, lh, On, width)
        val _ = pause_microseconds(200)
    in
        drain(left - 1, f, r, d, width, view, lh)
    end

fun band_exact{nD1,tD1:nat}{n:nat} .<n>. (
    left: int(n),
    d: !DocOf(nD1, tD1),
    line: int,
    bottom: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else if igt(test_line_y(d, line), bottom) then
        0
    else
        band_exact(
            left - 1,
            d,
            line + 1,
            bottom,
            acc + test_miss(igt(doc_visual_line_rows(d, doc_line_ix(d, line)), 0))
        )

fun same_lines{nD1,tD1,nD2,tD2:nat}{n:nat} .<n>. (
    left: int(n),
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else
        same_lines(
            left - 1,
            a,
            b,
            i + 1,
            acc
                + test_miss(ieq(test_line_y(a, i), test_line_y(b, i))
                    andalso ieq(test_line_step(a, i), test_line_step(b, i)))
        )

fun same_lines_checked{nD1,tD1,nD2,tD2:nat}(
    count: int,
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then same_lines(n, a, b, 0, 0) else 1
end

fun node_geometry_differs{nD1,tD1,nD2,tD2:nat}(
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    i: int
): Nat =
    case+ node_ix(doc_node_count(a), airlock_int(i)) of
    | @{found = false, at = _} => 1
    | @{found = true, at = ia} => (
            case+ node_ix(doc_node_count(b), airlock_int(i)) of
            | @{found = false, at = _} => 1
            | @{found = true, at = ib} => test_miss(ieq(test_node_y(a, ia), test_node_y(b, ib))
                    andalso ieq(test_node_height(a, ia), test_node_height(b, ib)))
        )

fun same_nodes{nD1,tD1,nD2,tD2:nat}{n:nat} .<n>. (
    left: int(n),
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2),
    i: int,
    acc: Nat
): Nat =
    if left = 0 then
        acc
    else
        same_nodes(left - 1, a, b, i + 1, acc + node_geometry_differs(a, b, i))

fun same_nodes_checked{nD1,tD1,nD2,tD2:nat}(
    count: int,
    a: !DocOf(nD1, tD1),
    b: !DocOf(nD2, tD2)
): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then same_nodes(n, a, b, 0, 0) else 1
end

fun band_checked{nD1,tD1:nat}(count: int, d: !DocOf(nD1, tD1), bottom: int): Nat = let
    val n = airlock_int(count)
in
    if n >= 0 then
        band_exact(n, d, 0, bottom, 0)
    else
        1
end

fun deferred_rows_match_full(f: !Font, r: !Rend): Nat = let
    val width = 360
    val lines = 80
    var full: Doc = doc_open()
    val () = deferred_text(full, lines)
    val () = doc_set_caret_move(full, 0)
    var deferred: Doc = doc_open()
    val () = deferred_text(deferred, lines)
    val () = doc_set_caret_move(deferred, 0)
    val lh = font_document_line_px(f, font_line_h(f))
    val () = visual_layout_prepare(f, r, full, width, ViewRead)
    val _ = doc_layout_mode(f, full, lh, On, width)
    val view: VisualViewport = @{anchorLine = ~1, offset = 0LL, height = test_pane(lh * 6)}
    val _ = visual_layout_prepare_band(f, r, deferred, width, ViewRead, lh, view)
    val started = visual_layout_pending(deferred)
    val visible = band_checked(lines, deferred, view.height)
    val leftover = drain(25000, f, r, deferred, width, view, lh)
    val a = doc_visual_take(full)
    val b = doc_visual_take(deferred)
    val differ = compare_rows(a, b)
    val () = doc_visual_put(full, a)
    val () = doc_visual_put(deferred, b)
    val heights = test_miss(ieq(
        doc_layout_mode(f, full, lh, On, width),
        doc_layout_mode(f, deferred, lh, On, width)
    ))
    (* Deferred geometry came from incremental relayouts; it must equal a full one. *)
    val geometry = (
        if ine(doc_nlines(full), doc_nlines(deferred))
            orelse ine(doc_nnodes(full), doc_nnodes(deferred))
        then
            1
        else
            same_lines_checked(doc_nlines(full), full, deferred)
                + same_nodes_checked(doc_nnodes(full), full, deferred)
    ): Nat
    val () = print_string("event=visual_deferred pending_after_band=")
    val () = print_int(started)
    val () = print_string(" visible_pending=")
    val () = print_int(visible)
    val () = print_string(" leftover=")
    val () = print_int(leftover)
    val () = print_string(" row_mismatches=")
    val () = print_int(differ)
    val () = print_string(" height_mismatch=")
    val () = print_int(heights)
    val () = print_string(" geometry_mismatches=")
    val () = print_int(geometry)
    val () = print_newline()
    val () = pending_work_publish(doc_free(full))
    val () = pending_work_publish(doc_free(deferred))
in
    geometry + test_miss(igt(started, 0)) + visible + leftover + differ + heights
end

(* The parallel wrap switch of the worker configuration: "0" is the main-thread budget path,
   anything else the workers. *)
fun set_wrap_mode(mode: string): void = workers_set_wrap(toggle_of(c_strcmp(mode, "0") <> 0))

(* The switch is read per step: "0" = main-thread budget path, "1" = workers. *)
fun deferred_in_mode(f: !Font, r: !Rend, mode: string): Nat = let
    val () = set_wrap_mode(mode)
    val () = print_string("event=visual_deferred_mode parallel=")
    val () = print_string(mode)
    val () = print_newline()
    val errors = deferred_rows_match_full(f, r)
    val () = set_wrap_mode("1")
in
    errors
end

implement native_visual_layout_cases(f, r) = let
    val before = mem_live()
    var d: Doc = doc_open()
    val body = test(f, r, d)
    val markup = markdown(f, r)
    val hard = hard_lines(f, r) + crlf_and_guards(f, r)
    val nav = navigation(f, r)
    val fold = folding_and_task(f, r) + scroll_past_int_case(f, r) + math_geometry(f, r)
    val lp = live_preview_heading_selection(f, r)
    val errors = body + markup + hard + nav + fold + lp
    val () = pending_work_publish(doc_free(d))
    val delta = mem_live() - before
    val scale = wrap_scale(f, r, 64) + wrap_scale(f, r, 256) + wrap_scale(f, r, 1024)
    val clipping =
        paragraph_bidi_rows(f, r)
            + owned_row_plans(f, r)
            + strong_one_pass(f, r)
            + nested_clips(r)
            + clip_fraction_edges(r)
            + clips_share_batch(r)
            + painted_widths(f)
            + warm_layout(f, r)
            + hanging_indent(f, r)
    val sequential = deferred_in_mode(f, r, "0")
    val parallel = deferred_in_mode(f, r, "1")
    val embedded = embedded_documents(f, r) + sequential + parallel
    val () = println!(
        "event=native_visual_layout errors=",
        errors,
        " retained_font_source_bytes=",
        delta
    )
    val () = println!(
        "event=visual_cases body=",
        body,
        " markdown=",
        markup,
        " hard=",
        hard,
        " navigation=",
        nav,
        " fold=",
        fold
    )
in
    embedded + clipping + (errors + (scale))
end

(* Usage: wrap_apply_index_contracts GENERATED UCD PRIMARY FALLBACK SYMBOL EMOJI NOTE...
   Worker results that land only on lines the main thread already shaped (BUG-050) must leave
   the visual node index of the document's rows in place. Without a display, the rows are built
   the way layout_golden builds them (projection, placeholder rows, lines shaped off the document
   with visual_wrap_segment): the first half of the pending lines is shaped twice into two result
   sets. The first set is spliced in (visual_wrap_apply) and the document laid out, which builds
   the index. The second set holds the same lines, now settled, while the second half is still
   pending: as background_parallel does, it is spliced in, the rows are marked only when a line
   took rows, and the next frame lays the document out under the same key. Then
   doc_visual_node_bottom(d, 0) must still be found and every node bottom must equal the one a
   fresh full layout of the same rows gives. Then the lines still pending are shaped and spliced in
   the same way: they take rows (count > 0), the rows are marked and the layout rebuilds the index,
   which must again equal a fresh full layout's. Each note is checked at 160 px in read and edit mode.
   Prints event=wrap_apply_index status=failed ... per miss and the summary
   event=wrap_apply_index_contracts errors=N; exit 1 on any error. *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "support/test_errors.hats"
#include "common.hats"
#include "./../support/test_compare.hats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "flag.sats"
staload "airlock.sats"
staload "os/cstr.sats"
staload "os/process.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "data_font/text/font_text.sats"
staload "data_font/text/font_text_types.sats"
staload "data_ast/document/doc.sats"
#include "support/test_font_files.hats"
#include "support/test_doc_load.hats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/document/doc_layout_cache.sats"
#include "support/test_layout_px.hats"
staload "data_ast/layout/layout_engine.sats"
staload "data_ast/layout/visual_rows.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "support/test_os_airlock.sats"

#define FONT_PIXELS 16
#define FIRST_NOTE 7
(* a row record: VISUAL_ROW_WORDS words *)
#define ROW_BYTES 40
#define SCRATCH_BYTES 256
#define WIDTH_PIXELS 160

(* ---- shaping off the document, as a worker does ---- *)
fun row_total(out: !Buf): Nat = buf_len(out) / ROW_BYTES

fun shape_line(
    f: !Font,
    source: !Buf,
    input: VisualLineInput,
    scratch: &Buf >> _,
    shaped: &VisualShaped >> _
): void = let
    val () = buf_clear(scratch)
    val held = buffer_append_sized(scratch, source, input.a, input.b - input.a)
    var out: Buf = buf_make(SCRATCH_BYTES)
    var complete: bool = true
    val paragraph = visual_wrap_segment(f, scratch, input.target, input.style, out, complete)
    val whole = (
        case+ held of
        | RangeCopied() => complete
        | RangeOutside() => false
    ): bool
    val count: intGte(~1) = if whole then row_total(out) else ~1
    val () = visual_shaped_add(f, shaped, input.line, input.a, out, 0, count, paragraph)
in
    buf_free(out)
end

(* Every pending line of the `left` lines from `line` on, below `stop`, is shaped into `shaped`. *)
fun shape_pending{nD1,tD1:nat}{n,l:nat | l + n <= DOC_LINE_MAX} .<n>. (
    left: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    line: int(l),
    stop: int,
    cur: &natLte(nD1) >> _,
    scratch: &Buf >> _,
    shaped: &VisualShaped >> _
): void =
    if left = 0 then
        ()
    else if ige(line, stop) then
        ()
    else let
        val () = (
            case+ visual_rows_line_pending(rows, line) of
            | LinePending() => let
                    val input = visual_wrap_line_input(d, rows, line, cur)
                    val+ VisualRows(source, m, l, data, count, key, plans) = rows
                in
                    if input.shaped then
                        shape_line(f, source, input, scratch, shaped)
                    else
                        ()
                end
            | LineSettled() => ()
            | LineOutsideTable() => println!("line ", line, " outside_table")
        ): void
    in
        shape_pending(left - 1, f, d, rows, line + 1, stop, cur, scratch, shaped)
    end

(* The pending lines of the first half of the document, shaped off the document. *)
fun first_half{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), rows: !VisualRows): VisualShaped = let
    var shaped = visual_shaped_make(doc_nlines(d))
    var cur: natLte(nD1) = 0
    var scratch: Buf = buf_make(SCRATCH_BYTES)
    val () = shape_pending(doc_nlines(d), f, d, rows, 0, doc_nlines(d) / 2, cur, scratch, shaped)
    val () = buf_free(scratch)
in
    shaped
end

fun pending_into{nD1,tD1:nat}{b:bool}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    state: !option_vt(VisualRows, b),
    shaped: &VisualShaped >> _
): void =
    case+ state of
    | Some_vt(rows) => let
            var cur: natLte(nD1) = 0
            var scratch: Buf = buf_make(SCRATCH_BYTES)
            val () =
                shape_pending(doc_nlines(d), f, d, rows, 0, doc_nlines(d), cur, scratch, shaped)
        in
            buf_free(scratch)
        end
    | None_vt() => ()

(* Every line still pending in the document's rows, shaped off the document. *)
fun rest_shaped{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1)): VisualShaped = let
    var shaped = visual_shaped_make(doc_nlines(d))
    val state = doc_visual_take(d)
    val () = pending_into(f, d, state, shaped)
    val () = doc_visual_put(d, state)
in
    shaped
end

(* ---- node bottoms of the visual index ---- *)
(* Word i is node i's bottom, ~1 when the index has none. *)
fun bottom_words{n,t:nat}{i:nat | i <= n} .<n-i>. (
    d: !DocOf(n, t),
    n: int(n),
    i: int(i),
    g: !BufN(4 * n + 4)
): void =
    if i >= n then
        ()
    else let
        val bottom = doc_visual_node_bottom(d, i)
        val () =
            if bottom.found then
                bufn_set32(g, i, bottom.value)
            else
                bufn_set32(g, i, ~1)
    in
        bottom_words(d, n, i + 1, g)
    end

fun bottoms{n,t:nat}(d: !DocOf(n, t)): BufN(4 * n + 4) = let
    val n = doc_node_count(d)
    val g = bufn_make(4 * n + 4)
    val () = bottom_words(d, n, 0, g)
in
    g
end

(* The first node whose bottom differs, ~1 when none. *)
fun first_differing{n:nat}{i:nat | i <= n} .<n-i>. (
    n: int(n),
    i: int(i),
    a: !BufN(4 * n + 4),
    b: !BufN(4 * n + 4)
): int =
    if i >= n then
        ~1
    else if ine(bufn_get32(a, i), bufn_get32(b, i)) then
        i
    else
        first_differing(n, i + 1, a, b)

(* ---- one note, one mode ---- *)
fun mode_name(mode: ViewMode): string =
    case+ mode of
    | ViewRead() => "read"
    | ViewEdit() => "edit"

fun is_read(mode: ViewMode): Toggle =
    case+ mode of
    | ViewRead() => On
    | ViewEdit() => Off

fun layout_full{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    mode: ViewMode
): void = let
    val () = doc_layout_cache_drop(d)
    val height = doc_layout_mode(f, d, lh, is_read(mode), WIDTH_PIXELS)
in (* height: compared through the node bottoms *)
    seen_int(height)
end

(* The second result set spliced in as background_parallel does: rows marked only when a
   line took rows, then the next frame's layout under the same key. *)
fun background_apply{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    lh: PxSumNat,
    mode: ViewMode,
    shaped: &VisualShaped >> _
): int = let
    val state = doc_visual_take(d)
in
    case+ state of
    | ~None_vt() => let
            val () = doc_visual_put(d, None_vt())
        in
            ~1
        end
    | ~Some_vt(rows0) => let
            var rows = rows0
            val wrapped = visual_wrap_apply(f, d, rows, shaped)
            val () = doc_visual_put(d, Some_vt(rows))
            val () =
                if wrapped.count > 0 then
                    doc_layout_mark_rows(d, wrapped.first, wrapped.last)
                else
                    ()
            val height = doc_layout_mode(f, d, lh, is_read(mode), WIDTH_PIXELS)
            (* height: compared through the node bottoms *)
            val () = seen_int(height)
        in
            wrapped.count
        end
end

fun index_errors{n,t:nat}(
    f: !Font,
    d: !DocOf(n, t),
    lh: PxSumNat,
    mode: ViewMode,
    applied: int
): Nat = let
    val kept = doc_visual_node_bottom(d, 0)
    val now = bottoms(d)
    val () = layout_full(f, d, lh, mode)
    val fresh = bottoms(d)
    val differing = first_differing(doc_node_count(d), 0, now, fresh)
    val () =
        if kept.found then
            ()
        else
            println!(
                "event=wrap_apply_index status=failed reason=index_lost applied=",
                applied,
                " nodes=",
                doc_node_count(d)
            )
    val () =
        if ige(differing, 0) then
            println!(
                "event=wrap_apply_index status=failed reason=bottom_differs node=",
                differing,
                " applied=",
                applied
            )
        else
            ()
    val () = bufn_free(now)
    val () = bufn_free(fresh)
in
    test_miss(kept.found) + test_miss(ilt(differing, 0))
end

fun checked{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), mode: ViewMode): Nat = let
    val key = visual_layout_key(f, d, WIDTH_PIXELS, mode)
    var notes1: WorkReports
    var rows = visual_projection_make(d, key, notes1)
    val () = work_reports_print(notes1)
    var notes2: WorkReports
    val previous = visual_projection_make(d, key, notes2)
    val () = work_reports_print(notes2)
    val () = visual_wrap_carry(f, d, rows, previous)
    val () = visual_rows_dispose(previous)
    var first = first_half(f, d, rows)
    var again = first_half(f, d, rows)
    val placed = visual_wrap_apply(f, d, rows, first)
    val () = visual_shaped_dispose(first)
    val pending = visual_rows_pending(rows)
    val () = doc_visual_put(d, Some_vt(rows))
    val lh = font_document_line_px(f, font_line_h(f))
    val () = layout_full(f, d, lh, mode)
    val built = doc_visual_node_bottom(d, 0)
    val applied = background_apply(f, d, lh, mode, again)
    val () = visual_shaped_dispose(again)
    (* the case needs lines taken first, lines still pending and an index to keep *)
    val setup = test_miss(placed.count > 0) + test_miss(pending > 0) + test_miss(built.found)
    val () =
        if setup > 0 then
            println!(
                "event=wrap_apply_index status=failed reason=setup placed=",
                placed.count,
                " pending=",
                pending,
                " index=",
                built.found
            )
        else
            ()
    val kept = index_errors(f, d, lh, mode, applied)
    (* then the lines still pending take rows: the rows are marked and the index rebuilt *)
    var rest = rest_shaped(f, d)
    val taken = background_apply(f, d, lh, mode, rest)
    val () = visual_shaped_dispose(rest)
    val rebuilt = test_miss(taken > 0) + index_errors(f, d, lh, mode, taken)
    val errors = setup + kept + rebuilt
    val () = print!("note mode=")
    val () = print_string(mode_name(mode))
    val () = println!(
        " lines=",
        doc_nlines(d),
        " nodes=",
        doc_node_count(d),
        " pending=",
        pending,
        " applied=",
        applied,
        " taken=",
        taken,
        " errors=",
        errors
    )
in
    errors
end

fun in_mode(f: !Font, path: string, mode: ViewMode): Nat = let
    var d: Doc = doc_open()
    val loaded = doc_load(d, path)
    val () = doc_set_caret_move(d, 0)
    val errors = (
        if loaded then
            checked(f, d, mode)
        else let
            val () = println!("event=wrap_apply_index status=failed reason=load path=", path)
        in
            1
        end
    ): Nat
in
    pending_work_publish(doc_free(d));
    errors
end

fun notes{r:nat} .<r>. (left: int(r), f: !Font, i: Int, errors: Nat): Nat =
    if left = 0 then
        errors
    else let
        val path = argument_at(i)
        val () = println!("section ", path)
        val read = in_mode(f, path, ViewRead())
        val edit = in_mode(f, path, ViewEdit())
    in
        notes(left - 1, f, i + 1, errors + read + edit)
    end

fun enabled(f: !Font): bool = let
    val location: NativeAssetLocation = @{generated = argument_at(1), source = argument_at(2)}
in
    case+ font_text_enable(f, location) of
    | ~FontTextEnabled() => true
    | ~FontTextAlreadyEnabled() => true
    | ~FontTextAssetsFailed(e) => false
end

implement main0() = let
    val count = airlock_int(argument_count() - FIRST_NOTE)
in
    if count < 1 then
        exit(2)
    else let
        val f = font_open()
        val primary = font_use_file(f, argument_at(3))
        val fallback = font_use_fallback_file(f, argument_at(4))
        val symbol = font_use_symbol_file(f, argument_at(5))
        val emoji = font_use_emoji_file(f, argument_at(6))
        val () = font_set_px(f, FONT_PIXELS)
        val ok = primary andalso fallback andalso symbol andalso emoji andalso enabled(f)
        val errors = (if ok then notes(count, f, FIRST_NOTE, 0) else 1): Nat
        val () =
            if ok then
                ()
            else
                println!("event=wrap_apply_index status=failed reason=fonts")
        val () = println!("event=wrap_apply_index_contracts errors=", errors)
        val () = font_free(f)
    in
        if errors > 0 then exit(1) else ()
    end
end

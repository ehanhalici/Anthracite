(* Layout fingerprint: each fixture note laid out at several wrap widths in both view modes on
   the vendored faces (16 px), without a display. The rows are built the way the program builds
   them without a renderer: projection (visual_projection_make), placeholder rows
   (visual_wrap_carry from an empty previous build), every pending line shaped off the document
   (visual_wrap_segment, the worker path) and spliced in (visual_wrap_apply), then the document
   layout (doc_layout_mode). Printed in integer units: per line its y, step, wrap target and
   row count; per row its source range, width, ordinal and style (px, height, ascent, top); per
   node its kind, range, depth, y and height. golden_check.py compares the output byte for byte
   with tests/workspace/layout_golden.golden; nothing here rewrites the golden.
   Arguments: generated asset directory, Unicode source directory, primary, fallback, symbol and
   emoji face, then per fixture note its name, file and widths ("all", "sweep" or one width). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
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
staload "data_ast/syntax/ast_dump.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "foundation/work_tally.sats"
staload "core_runtime/work_publish.sats"
staload "support/test_os_airlock.sats"

#define FONT_PIXELS 16
#define FIRST_FIXTURE 7
(* VISUAL_ROW_WORDS words of 4 bytes. *)
#define ROW_BYTES 40
#define SCRATCH_BYTES 256
#define SWEEP_FIRST 24
#define SWEEP_LAST 400

(* ---- building the rows without a renderer ---- *)
fun row_total(out: !Buf): Nat = buf_len(out) / ROW_BYTES

(* One pending line shaped alone, as a worker shapes it; count ~1 when its rows did not fit. *)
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
    (* The shaping reports (native_span lines) are logged where the line was shaped. *)
    val () = font_work_publish(f)
in
    buf_free(out)
end

fun shape_pending{nD1,tD1:nat}{n,l:nat | l + n <= DOC_LINE_MAX} .<n>. (
    left: int(n),
    f: !Font,
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    line: int(l),
    cur: &natLte(nD1) >> _,
    scratch: &Buf >> _,
    shaped: &VisualShaped >> _
): void =
    if left = 0 then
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
        shape_pending(left - 1, f, d, rows, line + 1, cur, scratch, shaped)
    end

fun built_rows{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode
): VisualRows = let
    val key = visual_layout_key(f, d, width, mode)
    var notes1: WorkReports
    var rows = visual_projection_make(d, key, notes1)
    val () = work_reports_print(notes1)
    var notes2: WorkReports
    val previous = visual_projection_make(d, key, notes2)
    val () = work_reports_print(notes2)
    val () = visual_wrap_carry(f, d, rows, previous)
    val () = font_work_publish(f)
    val () = visual_rows_dispose(previous)
    var shaped = visual_shaped_make(doc_nlines(d))
    var cur: natLte(nD1) = 0
    var scratch: Buf = buf_make(SCRATCH_BYTES)
    val () = shape_pending(doc_nlines(d), f, d, rows, 0, cur, scratch, shaped)
    val () = buf_free(scratch)
    val wrapped = visual_wrap_apply(f, d, rows, shaped)
    val () = font_work_publish(f)
    val () = visual_shaped_dispose(shaped)
    val () = println!("wrapped lines=", wrapped.count, " pending=", visual_rows_pending(rows))
in
    rows
end

(* ---- printing ---- *)
(* A hanging indent is printed only where a row has one, so rows without it read as before. *)
fun indent_note(indent: int): void =
    if ieq(indent, 0) then
        print_newline()
    else
        println!(" indent=", indent)

fun row_dump(rows: !VisualRows, i: Nat): void = let
    val @(ok, r) = visual_rows_at(rows, i)
in
    if ok then (
        print!(
            "  row ",
            i,
            " src=",
            r.start,
            "..",
            r.finish,
            " width=",
            r.width,
            " ordinal=",
            r.ordinal,
            " px=",
            r.px,
            " height=",
            r.height,
            " ascent=",
            r.ascent,
            " top=",
            r.top
        );
        indent_note(r.indent)
    ) else
        println!("  row ", i, " missing")
end

fun line_rows{n:nat} .<n>. (left: int(n), rows: !VisualRows, i: Nat): void =
    if left = 0 then
        ()
    else let
        val () = row_dump(rows, i)
    in
        line_rows(left - 1, rows, i + 1)
    end

fun line_dump{nD1,tD1:nat}(d: !DocOf(nD1, tD1), rows: !VisualRows, line: DocLine): void = let
    val @{found = has_first, at = first} = visual_rows_first(rows, line)
    val @{found = has_count, at = count} = visual_rows_count(rows, line)
    val @{found = has_target, value = target} = visual_rows_target(rows, line)
    val () = println!(
        "line ",
        line,
        " y=",
        test_line_y(d, line),
        " step=",
        test_line_step(d, line),
        " target=",
        (if has_target then target else ~1): int,
        " rows=",
        (if has_count then count else ~1): int
    )
    val n = airlock_int(if has_count then count else 0)
in
    if n < 0 then
        println!("line ", line, " status=rejected reason=negative_rows")
    else if has_first then
        line_rows(n, rows, first)
    else
        ()
end

fun lines_dump{nD1,tD1:nat}{n,l:nat | l + n <= DOC_LINE_MAX} .<n>. (
    left: int(n),
    d: !DocOf(nD1, tD1),
    rows: !VisualRows,
    line: int(l)
): void =
    if left = 0 then
        ()
    else let
        val () = line_dump(d, rows, line)
    in
        lines_dump(left - 1, d, rows, line + 1)
    end

fun nodes_dump{n,t,i:nat | i <= n} .<n-i>. (d: !DocOf(n, t), n: int(n), i: int(i)): void =
    if i = n then
        ()
    else let
        val () = print!("node ", i, " ")
        val () = print_string(kind_name(doc_node_kind_at(d, i)))
        val () = println!(
            " src=",
            doc_node_start_at(d, i),
            "..",
            doc_node_end_at(d, i),
            " depth=",
            doc_node_depth_at(d, i),
            " y=",
            test_node_y(d, i),
            " height=",
            test_node_height(d, i)
        )
    in
        nodes_dump(d, n, i + 1)
    end

fun nodes_of{n,t:nat}(d: !DocOf(n, t)): void = nodes_dump(d, doc_node_count(d), 0)

fun stored_dump{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = let
    val state = doc_visual_take(d)
    val () = (
        case+ state of
        | Some_vt(rows) => lines_dump(doc_nlines(d), d, rows, 0)
        | None_vt() => println!("rows none")
    ): void
in
    doc_visual_put(d, state)
end

fun mode_name(mode: ViewMode): string =
    case+ mode of
    | ViewRead() => "read"
    | ViewEdit() => "edit"

fun is_read(mode: ViewMode): Toggle =
    case+ mode of
    | ViewRead() => On
    | ViewEdit() => Off

(* One fixture at one width and mode, on a fresh document (no cached layout). *)
fun laid_out(f: !Font, path: string, width: PxNat, mode: ViewMode): void = let
    var d: Doc = doc_open()
    val loaded = doc_load(d, path)
    val () = doc_set_caret_move(d, 0)
    val () = print!("== width=", width, " mode=")
    val () = print_string(mode_name(mode))
    val () = println!(" loaded=", loaded, " lines=", doc_nlines(d), " nodes=", doc_nnodes(d))
    val rows = built_rows(f, d, width, mode)
    val () = doc_visual_put(d, Some_vt(rows))
    val () = doc_layout_cache_drop(d)
    val lh = font_document_line_px(f, font_line_h(f))
    val height = doc_layout_mode(f, d, lh, is_read(mode), width)
    (* as the shell does after a frame: the reports of the layout come before what is printed of it *)
    val () = font_work_publish(f)
    val () = println!("layout height=", height, " line_height=", lh)
    val () = stored_dump(d)
    val () = nodes_of(d)
in
    pending_work_publish(doc_free(d))
end

(* ---- width sweep: one summary line per wrap width ---- *)
(* Sums of the row starts and widths: any moved break changes them. *)
fun row_sums{n:nat} .<n>. (
    left: int(n),
    rows: !VisualRows,
    i: Nat,
    starts: int,
    widths: int
): @(int, int) =
    if left = 0 then
        @(starts, widths)
    else let
        val @(ok, r) = visual_rows_at(rows, i)
        val start = (if ok then r.start else 0): int
        val width = (if ok then r.width else 0): int
    in
        row_sums(left - 1, rows, i + 1, starts + start, widths + width)
    end

fun swept(f: !Font, path: string, width: PxNat): void = let
    var d: Doc = doc_open()
    val loaded = doc_load(d, path)
    val () = doc_set_caret_move(d, 0)
    val rows = built_rows(f, d, width, ViewRead())
    val+ VisualRows(t, m, l, data, count, key, plans) = rows
    val total = airlock_int(count)
    val sums = (
        if total >= 0 then
            row_sums(total, rows, 0, 0, 0)
        else
            @(~1, ~1)
    ): @(int, int)
    val () = doc_visual_put(d, Some_vt(rows))
    val () = doc_layout_cache_drop(d)
    val lh = font_document_line_px(f, font_line_h(f))
    val height = doc_layout_mode(f, d, lh, On, width)
    val () = font_work_publish(f)
    val () = println!(
        "sweep width=",
        width,
        " loaded=",
        loaded,
        " rows=",
        total,
        " height=",
        height,
        " starts=",
        sums.0,
        " widths=",
        sums.1
    )
in
    pending_work_publish(doc_free(d))
end

fun sweep{r,w:nat | r + w <= PX_MAX} .<r>. (
    left: int(r),
    f: !Font,
    path: string,
    width: int(w)
): void =
    if left = 0 then
        ()
    else let
        val () = swept(f, path, width)
    in
        sweep(left - 1, f, path, width + 1)
    end

(* A width written as a number; one that is no width is reported and reads as 0. *)
fun width_written(spec: string): PxNat = let
    val width = airlock_int(c_atoi(spec))
in
    if width < 0 then let
        val () = println!("width ", spec, " rejected")
    in
        0
    end else if width <= PX_MAX_VALUE then
        width
    else let
        val () = println!("width ", spec, " rejected")
    in
        0
    end
end

(* "all": the narrow, middle and wide widths; otherwise the one width written. *)
fun widths(f: !Font, path: string, spec: string, mode: ViewMode): void =
    if ieq(c_strcmp(spec, "all"), 0) then let
        val () = laid_out(f, path, 40, mode)
        val () = laid_out(f, path, 160, mode)
    in
        laid_out(f, path, 700, mode)
    end else
        laid_out(f, path, width_written(spec), mode)

(* "sweep": read mode at every width from SWEEP_FIRST to SWEEP_LAST pixels, one summary line each,
   so a break that moves at any of these widths shows; otherwise both modes at `spec`. *)
fun fixture(f: !Font, name: string, path: string, spec: string): void = let
    val () = println!("section ", name)
in
    if ieq(c_strcmp(spec, "sweep"), 0) then
        sweep(SWEEP_LAST - SWEEP_FIRST + 1, f, path, SWEEP_FIRST)
    else let
        val () = widths(f, path, spec, ViewRead())
    in
        widths(f, path, spec, ViewEdit())
    end
end

fun fixtures{r:nat} .<r>. (left: int(r), f: !Font, i: Int): void =
    if left = 0 then
        ()
    else let
        val () = fixture(f, argument_at(i), argument_at(i + 1), argument_at(i + 2))
    in
        fixtures(left - 1, f, i + 3)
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
    val triples = airlock_int((argument_count() - FIRST_FIXTURE) / 3)
in
    if triples < 1 then
        exit(2)
    else if ine(argument_count(), FIRST_FIXTURE + 3 * triples) then
        exit(2)
    else let
        val f = font_open()
        val primary = font_use_file(f, argument_at(3))
        val fallback = font_use_fallback_file(f, argument_at(4))
        val symbol = font_use_symbol_file(f, argument_at(5))
        val emoji = font_use_emoji_file(f, argument_at(6))
        val () = font_set_px(f, FONT_PIXELS)
        val ok = primary andalso fallback andalso symbol andalso emoji andalso enabled(f)
        val () =
            if ok then
                fixtures(triples, f, FIRST_FIXTURE)
            else
                println!("event=layout_golden status=failed reason=fonts")
        val () = font_free(f)
    in
        if ok then () else exit(1)
    end
end

#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"
#include "foundation/doc_pixel_ops.hats"
staload "flag.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "foundation/pixel.sats"
staload "foundation/work_tally.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/document/doc_visual.sats"
staload "data_ast/layout/visual_rows.sats"
staload "data_ast/document/doc_geometry.sats"
staload "data_ast/document/doc_layout_cache.sats"
staload "data_ast/layout/layout_engine.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/font_owner.sats"
staload "core_render/render.sats"
staload "data_font/text/font_text.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/resources/font_document_metrics.sats"
staload "ui_workspace/common/ui_common.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/visual/visual_layout.sats"
staload "ui_workspace/visual/visual_wrap_parallel.sats"
staload "core_runtime/workers.sats"
#ifdef ANTHRACITE_PHASE_PROBE
#then
staload "core_runtime/performance.sats"

#endif

implement visual_layout_key(f, d, width, mode) = let
    val p = font_native_current(f, GlyphPrimaryFace())
    val a = font_native_current(f, GlyphFallbackFace())
    val y = font_native_current(f, GlyphSymbolFace())
    val e = font_native_current(f, GlyphEmojiFace())
    val metrics = font_document_metrics(f)
    val range = doc_view_range(d)
    val @(r0, r1) = doc_raw_lines(d, if is_view_read(mode) then On else Off)
in
    @{
        version = doc_layout_version(d),
        width = max(1, width),
        px = font_get_px(f),
        height = font_pane_document_line_px(f, font_line_h(f)),
        ascent = metrics.ascent,
        primary = p.font,
        fallback = a.font,
        symbol = y.font,
        emoji = e.font,
        primaryGeneration = p.generation,
        fallbackGeneration = a.generation,
        symbolGeneration = y.generation,
        emojiGeneration = e.generation,
        projection =
            if is_view_read(mode) then
                VisualRendered()
            else
                VisualSource(),
        sourceStart = range.start,
        sourceFinish = range.finish,
        rawStart = r0,
        rawFinish = r1,
        build = 0
    }
end

staload "airlock.sats"
staload "mem.sats"

(* Viewport overscan above and below, in viewport heights / 2. *)
macdef BAND_OVERSCAN_HALVES = 1LL
(* The re-layouts one band may spend settling: each shapes at least one line, and more is left to
   the next frame. *)
macdef BAND_SETTLE_STEPS = 4
macdef next_build() = visual_next_build()

(* Copies every field (record updates through `var` miscompile in patsopt). *)
fn with_build(k: VisualKey, build: Nat):<> VisualKey =
    @{
        version = k.version,
        width = k.width,
        px = k.px,
        height = k.height,
        ascent = k.ascent,
        primary = k.primary,
        fallback = k.fallback,
        symbol = k.symbol,
        emoji = k.emoji,
        primaryGeneration = k.primaryGeneration,
        fallbackGeneration = k.fallbackGeneration,
        symbolGeneration = k.symbolGeneration,
        emojiGeneration = k.emojiGeneration,
        projection = k.projection,
        sourceStart = k.sourceStart,
        sourceFinish = k.sourceFinish,
        rawStart = k.rawStart,
        rawFinish = k.rawFinish,
        build = build
    }

fn built_key{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    build: Nat
):<1> VisualKey = with_build(visual_layout_key(f, d, width, mode), build)

(* A deferred rebuild may reuse the previous rows when they were built under the same width,
   faces and projection (the version and the caret lines may differ). *)
fn carries(rows: !VisualRows, old: !VisualRows, fill: RowsFill):<1> bool = let
    val+ VisualRows(t, m, l, data, n, key, plans) = rows
    val+ VisualRows(old_text, old_map, old_lines, old_data, old_n, previous, old_plans) = old
in
    case+ fill of
    | RowsExact() => false
    | RowsDeferred() => visual_key_carry_matches(previous, key)
end

(* Lines with unchanged inputs keep their rows (visual_wrap_carry); without usable previous
   rows, or for an exact build, every line is built anew. true: the rows were carried. *)
fn rebuilt{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    rows: &VisualRows >> VisualRows,
    old: Option_vt(VisualRows),
    fill: RowsFill
):<1> bool =
    case+ old of
    | ~None_vt() => (visual_wrap_build(f, r, d, rows, fill); false)
    | ~Some_vt(previous) =>
        if carries(rows, previous, fill) then let
            val () = visual_wrap_carry(f, d, rows, previous)
            val () = visual_rows_lend_index(previous, rows)
        in
            visual_rows_dispose(previous);
            true
        end else let
            val () = visual_rows_lend_index(previous, rows)
            val () = visual_rows_dispose(previous)
        in
            visual_wrap_build(f, r, d, rows, fill);
            false
        end

(* New rows leave the cached layout describing none of them, unless they were carried during a
   run of text edits: a carried line got new rows only when its projected bytes, target or style
   changed, which needs a changed node or text on it, and those lines lie inside the run's lines
   that layout_edited re-steps anyway (rendering_cache_invariants.md). *)
fn layout_after_rows{nD1,tD1:nat}(d: !DocOf(nD1, tD1), carried: bool):<1> void = let
    val edited = doc_layout_edited(d)
in
    if carried andalso edited.found then
        ()
    else
        doc_layout_cache_drop(d)
end

(* The reports, in their order, handed to f (each one after those already on it). *)
fun reports_to_font{n:nat} .<n>. (f: !Font, xs: WorkReportList(n)):<1> void =
    case+ xs of
    | ~WorkReportsNil() => ()
    | ~WorkReportsCons(x, rest) => let
            val () = font_report(f, x)
        in
            reports_to_font(f, rest)
        end

fn fresh{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    fill: RowsFill
):<1> void = let
    val build = next_build()
    var notes: WorkReports
    var rows = visual_projection_make(d, built_key(f, d, width, mode, build), notes)
    val () = reports_to_font(f, notes)
    val carried = rebuilt(f, r, d, rows, doc_visual_take(d), fill)
    val+ ~VisualRows(t, m, l, data, n, old, plans) = rows
    val () = doc_visual_put(
        d,
        Some_vt(VisualRows(t, m, l, data, n, built_key(f, d, width, mode, build), plans))
    )
in
    layout_after_rows(d, carried)
end

fn stored_matches{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode
):<1> bool = let
    val state = doc_visual_take(d)
    val hit =
        case+ state of
        | None_vt() => false
        | Some_vt(rows) => visual_rows_matches(rows, visual_layout_key(f, d, width, mode))
    val () = doc_visual_put(d, state)
in
    hit
end

fn stored_pending{b:bool}(state: !option_vt(VisualRows, b)):<1> [n:nat] int(n) =
    case+ state of
    | None_vt() => 0
    | Some_vt(rows) => visual_rows_pending(rows)

implement visual_layout_pending(d) = let
    val state = doc_visual_take(d)
    val count = stored_pending(state)
    val () = doc_visual_put(d, state)
in
    count
end

(* Faces load lazily while shaping, so the font part of the key can change from
   "not loaded" during this call; rows shaped here used the loaded faces. *)
(* In place: the stored rows keep their box; only the key's build field is refreshed. *)
fn rekey(rows: &VisualRows >> VisualRows, key: VisualKey):<!wrt> void = let
    val+ @VisualRows(t, m, l, data, n, old, plans) = rows
    val () = old := with_build(key, old.build)
    prval () = fold@(rows)
in
    ()
end

fn wrap_stored{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    range: VisualLineRange,
    budget: WrapBudget
):<1> [n:nat | n <= DOC_LINE_MAX] int(n) = let
    var state = doc_visual_take(d)
in
    case+ state of
    | @None_vt() => let
            prval () = fold@(state)
            val () = doc_visual_put(d, state)
        in
            0
        end
    | @Some_vt(rows) => let
            val wrapped = visual_wrap_lines(f, r, d, rows, range, budget)
            val () = rekey(rows, visual_layout_key(f, d, width, mode))
            prval () = fold@(state)
            val () = doc_visual_put(d, state)
            val () =
                if wrapped.count > 0 then
                    doc_layout_mark_rows(d, wrapped.first, wrapped.last)
                else
                    ()
        in
            wrapped.count
        end
end

fn wrap_range_within{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    range: VisualLineRange,
    budget: WrapBudget
):<1> [n:nat | n <= DOC_LINE_MAX] int(n) =
    if not(font_text_active(f)) orelse not(stored_matches(f, d, width, mode)) then
        0
    else let
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val t0 = performance_mark()
#endif
        val wrapped = wrap_stored(f, r, d, width, mode, range, budget)
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val () = performance_mark_end(PERF_PHASE_VISUAL_PREPARE, t0)
#endif
    in
        wrapped
    end

fn wrap_unbounded{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    range: VisualLineRange
):<1> [n:nat] int(n) = wrap_stored(f, r, d, width, mode, range, doc_nlines(d))

implement visual_layout_wrap_range(f, r, d, width, mode, range) =
    wrap_range_within(f, r, d, width, mode, range, doc_nlines(d))

implement visual_layout_prepare(f, r, d, width, mode) =
    if not(font_text_active(f)) then
        ()
    else let
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val t0 = performance_mark()
#endif
        val () =
            if stored_matches(f, d, width, mode)
            then (* lines shaped: prepare shapes the whole document, the count only matters to the budgeted callers *)
                seen_int(wrap_unbounded(f, r, d, width, mode, @{first = 0, last = doc_nlines(d)}))
            else
                fresh(f, r, d, width, mode, RowsExact())
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val () = performance_mark_end(PERF_PHASE_VISUAL_PREPARE, t0)
#endif
    in
        ()
    end

implement visual_layout_prepare_deferred(f, r, d, width, mode) =
    if not(font_text_active(f)) orelse stored_matches(f, d, width, mode) then
        ()
    else let
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val t0 = performance_mark()
#endif
        val () = fresh(f, r, d, width, mode, RowsDeferred())
#ifdef ANTHRACITE_PHASE_PROBE
#then
        val () = performance_mark_end(PERF_PHASE_VISUAL_PREPARE, t0)
#endif
    in
        ()
    end

(* Lines shaped around the caret by visual_layout_refresh (each side). *)
#define REFRESH_CARET_LINES 64
fn stored_view{b:bool}(state: !option_vt(VisualRows, b)):<> @(bool, PxNat, ViewMode) =
    case+ state of
    | None_vt() => @(false, 0, ViewEdit())
    | Some_vt(rows) => let
            val+ VisualRows(t, m, l, data, n, key, plans) = rows
            val mode = (
                case+ key.projection of
                | VisualRendered() => ViewRead()
                | VisualSource() => ViewEdit()
            ): ViewMode
        in
            @(true, key.width, mode)
        end

fn refresh_stored{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode
):<1> bool = let
    val () = visual_layout_prepare_deferred(f, r, d, width, mode)
    val line = doc_line_of(d, doc_caret(d))
    val nlines = doc_nlines(d)
    val near = @{
        (* clamp: a caret within 64 lines of the document start has a window clipped to line 0 *)
        first =
            if line >= REFRESH_CARET_LINES then
                line - REFRESH_CARET_LINES
            else
                0,
        (* one within 64 lines of its end has a window clipped to the line count *)
        last =
            if line < nlines - REFRESH_CARET_LINES then
                line + REFRESH_CARET_LINES
            else
                nlines
    }: VisualLineRange
    (* lines shaped: refresh only needs the rows rebuilt; doc_visual_active below is its answer *)
    val _ = visual_layout_wrap_range(f, r, d, width, mode, near)
in
    doc_visual_active(d)
end

implement visual_layout_refresh(f, r, d) =
    if doc_visual_active(d) then
        true
    else let
        val state = doc_visual_take(d)
        val @(stored, width, mode) = stored_view(state)
        val () = doc_visual_put(d, state)
    in
        if stored then
            refresh_stored(f, r, d, width, mode)
        else
            false
    end

(* A line line_at finds: below the line count, so below DOC_LINE_MAX. *)
typedef BandLine = [l:nat | l < DOC_LINE_MAX] int(l)

(* The lines of the viewport band (line_at of its top and bottom). *)
typedef Band = @{
    first = BandLine,
    last = BandLine
}

fn band_range(band: Band):<> VisualLineRange = @{first = band.first, last = band.last}

(* Binary search over the lines [lo, hi): hi - lo halves each step and is the measure; hi is a
   line count, below DOC_LINE_MAX + 1. A y above the first line (a view scrolled above the top)
   finds line 0: the line before lo = 0 is not taken. *)
fun line_search{nD1,tD1:nat}{v:int}{lo,hi:nat | lo <= hi; hi <= DOC_LINE_MAX} .<hi-lo>. (
    d: !DocOf(nD1, tD1),
    y: llint(v),
    lo: int(lo),
    hi: int(hi)
):<1> BandLine =
    if lo >= hi then
        (if lo >= 1 then lo - 1 else 0)
    else let
        val mid = lo + (hi - lo) / 2
    in
        if doc_line_top(d, mid) <= y then
            line_search(d, y, mid + 1, hi)
        else
            line_search(d, y, lo, mid)
    end

fn line_at{nD1,tD1:nat}{v:int}(d: !DocOf(nD1, tD1), y: llint(v)):<1> BandLine =
    line_search(d, y, 0, doc_nlines(d))

fn view_top{nD1,tD1:nat}(d: !DocOf(nD1, tD1), view: VisualViewport):<1> DocViewY = let
    val line = view.anchorLine
in
    if line < 0 then
        view.offset
    else
        doc_line_top(d, line) + view.offset
end

fn view_band{nD1,tD1:nat}(d: !DocOf(nD1, tD1), view: VisualViewport):<1> Band = let
    val top = view_top(d, view)
    val height = llint_of_int(view.height)
    val margin = height / 2LL * BAND_OVERSCAN_HALVES
in
    @{
        (* clamp: a band reaching above the document top (view offset above the top, margin) starts at y = 0 *)
        first =
            if top > margin then
                line_at(d, top - margin)
            else
                line_at(d, 0LL),
        last = line_at(d, top + height + margin)
    }
end

fn layout_height{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    mode: ViewMode,
    lh: PxSumNat,
    width: PxNat
):<1> DocPx = doc_layout_clocked(f, d, lh, if is_view_read(mode) then On else Off, width)

(* Shaping a line changes heights below it, which can move other lines into the
   band, so re-lay out until the band has no placeholders (bounded). *)
fun settle{nD1,tD1:nat}{n:nat} .<n>. (
    budget: Budget(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    lh: PxSumNat,
    view: VisualViewport
):<1> DocPx = let
    val height = layout_height(f, d, mode, lh, width)
    val wrapped = visual_layout_wrap_range(f, r, d, width, mode, band_range(view_band(d, view)))
in
    if wrapped = 0 then
        height
    else
        case+ budget_check(budget) of
        | BudgetExhausted() => layout_height(f, d, mode, lh, width)
        | BudgetLeft() => settle(budget_spend(budget), f, r, d, width, mode, lh, view)
end

implement visual_layout_prepare_band(f, r, d, width, mode, lh, view) = let
    (* Start workers (and their font loading) while this frame shapes the band. *)
    val () =
        if visual_layout_pending(d) > 0 orelse not(visual_wrap_parallel_available()) then
            ()
        else
            ()
    val () = visual_layout_prepare_deferred(f, r, d, width, mode)
in
    settle(budget_make(BAND_SETTLE_STEPS), f, r, d, width, mode, lh, view)
end

(* Worker threads shape off-screen lines; this frame only splices what they
   finished and queues more. Without workers the main thread shapes at most
   quota lines: below the band first, then above. *)
fn background_parallel{nD1,tD1:nat}(f: !Font, d: !DocOf(nD1, tD1), band: Band):<1> void = let
    val state = doc_visual_take(d)
in
    case+ state of
    | ~None_vt() => doc_visual_put(d, None_vt())
    | ~Some_vt(rows0) => let
            var rows = rows0
#ifdef ANTHRACITE_PHASE_PROBE
#then
            val t0 = performance_mark()
#endif
            val wrapped = visual_wrap_parallel_step(f, d, rows, band.last + 1)
#ifdef ANTHRACITE_PHASE_PROBE
#then
            val () = performance_mark_end(PERF_PHASE_VISUAL_PREPARE, t0)
#endif
            val () = doc_visual_put(d, Some_vt(rows))
        in
            if wrapped.count > 0 then
                doc_layout_mark_rows(d, wrapped.first, wrapped.last)
            else
                ()
        end
end

(* The lines above the band get what the lines below left of the quota. *)
fn background_above{nD1,tD1:nat}{q,b:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    band: Band,
    quota: int(q),
    below: int(b)
):<1> [n:nat | n <= DOC_LINE_MAX] int(n) =
    if below < quota then
        wrap_range_within(f, r, d, width, mode, @{first = 0, last = band.first - 1}, quota - below)
    else
        0

fn background_budget{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    width: PxNat,
    mode: ViewMode,
    band: Band,
    quota: WrapBudget
):<1> [n:nat | n <= DOC_LINE_MAX + DOC_LINE_MAX] int(n) = let
    val below = wrap_range_within(
        f,
        r,
        d,
        width,
        mode,
        @{first = band.last + 1, last = doc_nlines(d)},
        quota
    )
    val above = background_above(f, r, d, width, mode, band, quota, below)
in
    below + above
end

implement visual_layout_background(f, r, d, width, mode, view, quota) =
    if visual_layout_pending(d) <= 0 orelse not(stored_matches(f, d, width, mode)) then
        0
    else if visual_wrap_parallel_available() then let
        (* the workers shaped what this step splices: no line of the quota is spent here *)
        val () = background_parallel(f, d, view_band(d, view))
    in
        0
    end else
        background_budget(f, r, d, width, mode, view_band(d, view), quota)

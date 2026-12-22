#include "data_font/text/span/font_span_internal.hats"
#include "foundation/arith_strict.hats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/position/glyph_position_types.sats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"

macdef SPAN_ALLOCATION_ALLOWANCE_BYTES = 64LL
macdef SPAN_RUN_OBJECT_ALLOWANCE_BYTES = 1024LL

fn order_bytes{c:nat}(buffer: !BufN(c)):<> MemBytes =
    mem_bytes_add(mem_bytes_of_size(bufn_capacity(buffer)), SPAN_ALLOCATION_ALLOWANCE_BYTES)

fn array_bytes{e:int}(count: Sz, element: size_t(e)):<> MemBytes =
    mem_bytes_add(mem_bytes_array(count, element), SPAN_ALLOCATION_ALLOWANCE_BYTES)

fn native_run_bytes(run: !FontNativeRun):<> MemBytes = let
    val+ FontNativeRun(positioned, token) = run
    val+ PositionFrozen(glyphs, scale, direction) = positioned
    val+ GlyphRun(phase, meta, storage) = glyphs
    val+ GlyphStorage(capacity, cores, links, positions) = storage
in
    mem_bytes_add(
        mem_bytes_add(
            array_bytes(capacity, sizeof<GlyphCore>),
            array_bytes(capacity, sizeof<GlyphLinks>)
        ),
        mem_bytes_add(array_bytes(capacity, sizeof<GlyphPosition>), SPAN_RUN_OBJECT_ALLOWANCE_BYTES)
    )
end

fn slot_bytes(slot: !FontSpanSlot):<> MemBytes =
    case+ slot of
    | None_vt() => 0LL
    | Some_vt(run) => native_run_bytes(run)

fun runs_bytes{m,n,i:nat | i + m <= n; n <= SZ_MAX} .<m>. (
    left: int(m),
    runs: !FontSpanRunsOf(n),
    i: int(i),
    acc: MemBytes
):<1> MemBytes =
    if left = 0 then
        acc
    else let
        val+ @FontSpanRuns(pf, gc | p, n) = runs
        val (at, restore | cell) = array_ptr_takeout(pf | p, i2sz(i))
        val bytes = slot_bytes(!cell)
        prval () = pf := restore(at)
        prval () = fold@(runs)
    in
        runs_bytes(left - 1, runs, i + 1, mem_bytes_add(acc, bytes))
    end

implement font_span_memory_bytes(layout) = let
    val+ FontSpanLayout(analysis, items, runs, parts, order, n, width, direction) = layout
    val+ NativeTextItems(item_rows, ni) = items
    val+ FontSpanRuns(pf, gc | p, nr) = runs
in
    mem_bytes_add(
        mem_bytes_add(
            mem_bytes_add(
                native_text_analysis_memory_bytes(analysis),
                array_bytes(ni, sizeof<NativeTextItem>)
            ),
            mem_bytes_add(array_bytes(n, sizeof<FontSpanPart>), order_bytes(order))
        ),
        mem_bytes_add(
            mem_bytes_add(array_bytes(nr, sizeof<FontSpanSlot>), runs_bytes(nr, runs, 0, 0LL)),
            SPAN_RUN_OBJECT_ALLOWANCE_BYTES
        )
    )
end

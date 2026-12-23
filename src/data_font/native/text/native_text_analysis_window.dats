#include "data_font/private/native_text_analysis_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"

macdef ANALYSIS_BUFFER_ALLOWANCE_BYTES = 64LL
macdef ANALYSIS_OBJECT_ALLOWANCE_BYTES = 1024LL

(* The first scalar in [lo, hi) whose source start is not below source, or hi: the range halves
   per step, so hi - lo is the metric. *)
fun scalar_bound{n,lo,hi:nat | lo <= hi; hi <= n; n <= SZ_MAX} .<hi-lo>. (
    text: !ScalarTextOf(n),
    source: Nat,
    lo: int(lo),
    hi: int(hi)
):<1> [r:nat | lo <= r; r <= hi] int(r) =
    if lo >= hi then
        lo
    else let
        val middle = lo + (hi - lo) / 2
    in
        if scalar_start_at(text, middle) < source then
            scalar_bound(text, source, middle + 1, hi)
        else
            scalar_bound(text, source, lo, middle)
    end

fn source_boundary{n,i:nat | i <= n}(
    a: !NativeTextAnalysisOf(n),
    index: int(i),
    source: Nat,
    limit: Nat
):<1> bool = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val count = scalar_count(text)
in
    if index >= count then
        source = limit
    else
        scalar_start_at(text, index) = source andalso native_text_analysis_grapheme_at(a, index)
end

(* A window of more than one scalar ends inside the paragraph of its first scalar (first < last <= n). *)
fn within_paragraph{n,f,l:nat | f <= n; l <= n}(
    bidi: !BidiDocumentOf(n),
    first: int(f),
    last: int(l)
):<1> bool =
    if first = last then
        true
    else if first < last then
        last <= bidi_document_paragraph_end_at(bidi, first)
    else
        false

(* The source range [start, finish) lies inside the source and both ends are scalar boundaries
   (0 <= start <= finish is parsed by the caller). *)
fn window_valid{n,f,l:nat | f <= n; l <= n}(
    a: !NativeTextAnalysisOf(n),
    start: Nat,
    finish: Nat,
    first: int(f),
    last: int(l)
):<1> bool = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
    val limit = source_length
in
    finish <= limit
        andalso source_boundary(a, first, start, limit)
        andalso source_boundary(a, last, finish, limit)
        andalso within_paragraph(bidi, first, last)
end

(* The window's scalar i is the parent's scalar f + i, its source offsets counted from origin; nothing
   is copied for one that precedes it. *)
fn copy_scalar{p,n,f:nat | f + n <= p}{i,g:nat | i < n; n + 1 <= g}(
    parent: !NativeTextAnalysisOf(p),
    new_text: !ScalarTextOf(n),
    new_scripts: !ScriptItemsOf(n),
    flags: !BufN(g),
    new_bidi: !BidiDocumentOf(n),
    new_breaks: !LineBreakMapOf(n),
    index: int(i),
    source: int(f + i),
    origin: SourceOffset,
    count: int(n)
):<1> WindowScalar = let
    val+ NativeTextAnalysis(old, bidi, scripts, breaks, graphemes, source_length) = parent
in
    case+ scalar_put_window(new_text, index, old, source, origin) of
    | WindowScalarBeforeOrigin() => WindowScalarBeforeOrigin()
    | WindowScalarStored() => let
            val () = bidi_document_store_at(
                new_bidi,
                index,
                bidi_document_level_at(bidi, source),
                bidi_document_base_at(bidi, source),
                count
            )
            val () = script_items_put_at(
                new_scripts,
                index,
                native_text_analysis_script_at(parent, source)
            )
            val () =
                line_breaks_put_at(new_breaks, index, native_text_analysis_break(parent, source))
            val () = bufn_set(
                flags,
                index,
                if native_text_analysis_grapheme_at(parent, source) then
                    1
                else
                    0
            )
        in
            WindowScalarStored()
        end
end

(* left scalars of the window remain: the scalar at window index count - left is copied from the parent
   scalar last - left (last = first + count), so neither index is incremented. The copy stops at a scalar
   that precedes the origin. *)
fun copy_scalars{p,m,n,f:nat | m <= n; f + n <= p}{g:nat | n + 1 <= g} .<m>. (
    left: int(m),
    parent: !NativeTextAnalysisOf(p),
    new_text: !ScalarTextOf(n),
    new_scripts: !ScriptItemsOf(n),
    flags: !BufN(g),
    new_bidi: !BidiDocumentOf(n),
    new_breaks: !LineBreakMapOf(n),
    last: int(f + n),
    origin: SourceOffset,
    count: int(n)
):<1> WindowScalar =
    if left = 0 then
        WindowScalarStored()
    else
        case+ copy_scalar{p,n,f}(
            parent,
            new_text,
            new_scripts,
            flags,
            new_bidi,
            new_breaks,
            count - left,
            last - left,
            origin,
            count
        ) of
        | WindowScalarBeforeOrigin() => WindowScalarBeforeOrigin()
        | WindowScalarStored() => copy_scalars{p,m - 1,n,f}(
                left - 1,
                parent,
                new_text,
                new_scripts,
                flags,
                new_bidi,
                new_breaks,
                last,
                origin,
                count
            )

fn make_window{p,n,f,z:nat | f + n <= p; p <= SCALAR_TEXT_LIMIT}(
    parent: !NativeTextAnalysisOf(p),
    first: int(f),
    start: ParagraphOffset,
    source_length: int(z),
    count: int(n)
):<1> NativeAnalysisRead = let
    (* The source start of the window: that of its first scalar (window_valid matched the two). *)
    val origin = (
        if count > 0 then let
            val+ NativeTextAnalysis(old, _, _, _, _, _) = parent
        in
            scalar_start_at(old, first)
        end else
            0
    ): SourceOffset
    val text = scalar_text_make(count, 0)
    val scripts = script_items_blank(count)
    val flags = bufn_make(count + 1)
    val bidi = bidi_document_blank(count)
    val breaks = line_breaks_sized(count)
    val () = line_breaks_put_at(breaks, count, BreakMandatory())
    val copied = copy_scalars{p,n,n,f}(
        count,
        parent,
        text,
        scripts,
        flags,
        bidi,
        breaks,
        first + count,
        origin,
        count
    )
    val () = bufn_set(flags, count, 1)
    val window = NativeTextAnalysis(text, bidi, scripts, breaks, flags, source_length)
in
    case+ copied of
    | WindowScalarStored() => NativeAnalysisAccepted(window)
    | WindowScalarBeforeOrigin() => let
            val () = native_text_analysis_dispose(window)
        in
            NativeAnalysisRejected(@{reason = AnalysisOffsets(), detail = start})
        end
end

fn window_rejected(start: ParagraphOffset):<> NativeAnalysisRead =
    NativeAnalysisRejected(@{reason = AnalysisSpan(), detail = start})

(* 0 <= start <= finish are the two comparisons here, the rest of a window is window_valid. *)
implement native_text_analysis_window(a, start, finish) =
    if start < 0 then
        window_rejected(start)
    else if finish < start then
        window_rejected(start)
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val count = scalar_count(text)
        val first = scalar_bound(text, start, 0, count)
        val last = scalar_bound(text, finish, first, count)
    in
        if window_valid(a, start, finish, first, last) then
            make_window(a, first, start, finish - start, last - first)
        else
            window_rejected(start)
    end

fn buffer_bytes_n{n:nat}(buffer: !BufN(n)):<> MemBytes =
    mem_bytes_add(mem_bytes_of_size(bufn_capacity(buffer)), ANALYSIS_BUFFER_ALLOWANCE_BYTES)

(* A typed column of count entries of element bytes each. *)
fn column_bytes_n{e:int}(count: Sz, element: size_t(e)):<> MemBytes =
    mem_bytes_add(mem_bytes_array(count, element), ANALYSIS_BUFFER_ALLOWANCE_BYTES)

implement native_text_analysis_memory_bytes(analysis) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = analysis
    val room = scalar_text_room(text)
    val+ BidiDocument(levels, bases, paragraphs, n) = bidi
    val+ ScriptItems(items, ni) = scripts
    val+ LineBreakMap(flags, nf) = breaks
in
    mem_bytes_add(
        mem_bytes_add(
            mem_bytes_add(column_bytes_n(room, sizeof<int>), column_bytes_n(room, sizeof<int>)),
            mem_bytes_add(column_bytes_n(room, sizeof<int>), buffer_bytes_n(levels))
        ),
        mem_bytes_add(
            mem_bytes_add(
                mem_bytes_add(
                    column_bytes_n(n, sizeof<BidiBaseByte>),
                    column_bytes_n(n, sizeof<int>)
                ),
                mem_bytes_add(column_bytes_n(ni, sizeof<int>), buffer_bytes_n(flags))
            ),
            mem_bytes_add(buffer_bytes_n(graphemes), ANALYSIS_OBJECT_ALLOWANCE_BYTES)
        )
    )
end

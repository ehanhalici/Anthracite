#include "data_font/private/native_text_analysis_internal.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "foundation/mem_bytes.sats"
staload _ = "foundation/mem_bytes.dats"

macdef ANALYSIS_BUFFER_ALLOWANCE_BYTES = 64LL
macdef ANALYSIS_OBJECT_ALLOWANCE_BYTES = 1024LL

(* The first scalar in [lo, hi) whose source start is not below source, or hi: the range halves
   per step, so hi - lo is the metric. *)
fun scalar_bound{n,lo,hi:nat | lo <= hi; hi <= n; 4 * n <= SZ_MAX} .<hi-lo>. (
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
        ieq(source, limit)
    else
        ieq(scalar_start_at(text, index), source) andalso native_text_analysis_grapheme_at(a, index)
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
        ile(last, bidi_document_paragraph_end_at(bidi, first))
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
    ile(finish, limit)
        andalso source_boundary(a, first, start, limit)
        andalso source_boundary(a, last, finish, limit)
        andalso within_paragraph(bidi, first, last)
end

(* The window's columns are allocated for n scalars (4n bytes per word column, n+1 flag bytes), so each copy
   below n is a proven offset. *)
fn word_column{n:nat | 4 * n <= SZ_MAX}(n: int(n)):<1> [c:nat | 4 * n <= c] BufN(c) =
    if n = 0 then bufn_make(1) else bufn_make(4 * n)

fn flag_column{n:nat | 4 * n <= SZ_MAX}(n: int(n)):<1> [c:nat | n + 1 <= c] BufN(c) =
    bufn_make(n + 1)

fn copy_scalar
    {p,n,f:nat | f + n <= p}
    {i,a,b,c,d,g:nat | i < n; 4 * n <= a; 4 * n <= b; 4 * n <= c; 4 * n <= d; n + 1 <= g}
(
    parent: !NativeTextAnalysisOf(p),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    codes: !BufN(d),
    flags: !BufN(g),
    new_bidi: !BidiDocumentOf(n),
    new_breaks: !LineBreakMapOf(n),
    index: int(i),
    source: int(f + i),
    origin: Nat,
    count: int(n)
):<1> void = let
    val+ NativeTextAnalysis(old, bidi, scripts, breaks, graphemes, source_length) = parent
    val script = native_text_analysis_script_at(parent, source)
    val () = bufn_set32(values, index, scalar_value_at(old, source))
    val () = bufn_set32(starts, index, scalar_start_at(old, source) - origin)
    val () = bufn_set32(ends, index, scalar_end_at(old, source) - origin)
    val () = bidi_document_store_at(
        new_bidi,
        index,
        bidi_document_level_at(bidi, source),
        bidi_document_base_at(bidi, source),
        count
    )
    val () = bufn_set32(codes, index, script.code)
    val () = line_breaks_put_at(new_breaks, index, native_text_analysis_break(parent, source))
in
    bufn_set(
        flags,
        index,
        if native_text_analysis_grapheme_at(parent, source) then
            1
        else
            0
    )
end

(* left scalars of the window remain: the scalar at window index count - left is copied from the parent
   scalar last - left (last = first + count), so neither index is incremented. *)
fun copy_scalars
    {p,m,n,f:nat | m <= n; f + n <= p}
    {a,b,c,d,g:nat | 4 * n <= a; 4 * n <= b; 4 * n <= c; 4 * n <= d; n + 1 <= g}
    .<m>.
(
    left: int(m),
    parent: !NativeTextAnalysisOf(p),
    values: !BufN(a),
    starts: !BufN(b),
    ends: !BufN(c),
    codes: !BufN(d),
    flags: !BufN(g),
    new_bidi: !BidiDocumentOf(n),
    new_breaks: !LineBreakMapOf(n),
    last: int(f + n),
    origin: Nat,
    count: int(n)
):<1> void =
    if left = 0 then
        ()
    else let
        val () = copy_scalar{p,n,f}(
            parent,
            values,
            starts,
            ends,
            codes,
            flags,
            new_bidi,
            new_breaks,
            count - left,
            last - left,
            origin,
            count
        )
    in
        copy_scalars{p,m - 1,n,f}(
            left - 1,
            parent,
            values,
            starts,
            ends,
            codes,
            flags,
            new_bidi,
            new_breaks,
            last,
            origin,
            count
        )
    end

fn assembled{n,a,b,c,d,g:nat | 4 * n <= a; 4 * n <= b; 4 * n <= c; 4 * n <= d; n + 1 <= g}(
    values: BufN(a),
    starts: BufN(b),
    ends: BufN(c),
    codes: BufN(d),
    flags: BufN(g),
    bidi: BidiDocumentOf(n),
    breaks: LineBreakMapOf(n),
    count: int(n),
    source_length: Nat
):<1> NativeAnalysisRead =
    NativeAnalysisAccepted(NativeTextAnalysis(
        scalar_text_of(values, starts, ends, count, 0),
        bidi,
        ScriptItems(codes, count),
        breaks,
        flags,
        source_length
    ))

fn make_window{p,n,f,s,e:nat | f + n <= p; 4 * p <= SZ_MAX; s <= e}(
    parent: !NativeTextAnalysisOf(p),
    first: int(f),
    origin: int(s),
    finish: int(e),
    count: int(n)
):<1> NativeAnalysisRead = let
    val values = word_column(count)
    val starts = word_column(count)
    val ends = word_column(count)
    val codes = word_column(count)
    val flags = flag_column(count)
    val bidi = bidi_document_blank(count)
    val breaks = line_breaks_sized(count)
    val () = line_breaks_put_at(breaks, count, BreakMandatory())
    val () = copy_scalars{p,n,n,f}(
        count,
        parent,
        values,
        starts,
        ends,
        codes,
        flags,
        bidi,
        breaks,
        first + count,
        origin,
        count
    )
    val () = bufn_set(flags, count, 1)
in
    assembled(values, starts, ends, codes, flags, bidi, breaks, count, finish - origin)
end

fn window_rejected(start: int):<> NativeAnalysisRead =
    NativeAnalysisRejected(@{reason = AnalysisSpan(), detail = start})

(* The module's gate for the plain source range: parsed once, then 0 <= start <= finish are the two
   comparisons that follow (the others are window_valid). *)
implement native_text_analysis_window(a, start, finish) = let
    val s = airlock_int(start)
    val e = airlock_int(finish)
in
    if s < 0 then
        window_rejected(start)
    else if e < s then
        window_rejected(start)
    else let
        val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = a
        val count = scalar_count(text)
        val first = scalar_bound(text, s, 0, count)
        val last = scalar_bound(text, e, first, count)
    in
        if window_valid(a, s, e, first, last) then
            make_window(a, first, s, e, last - first)
        else
            window_rejected(start)
    end
end

fn buffer_bytes_n{n:nat}(buffer: !BufN(n)):<> MemBytes =
    mem_bytes_add(mem_bytes_of_size(bufn_capacity(buffer)), ANALYSIS_BUFFER_ALLOWANCE_BYTES)

(* A typed column of count entries of element bytes each. *)
fn column_bytes_n(count: Nat, element: size_t):<> MemBytes =
    mem_bytes_add(mem_bytes_array(count, element), ANALYSIS_BUFFER_ALLOWANCE_BYTES)

implement native_text_analysis_memory_bytes(analysis) = let
    val+ NativeTextAnalysis(text, bidi, scripts, breaks, graphemes, source_length) = analysis
    val+ ScalarText(values, starts, ends, count, errors) = text
    val+ BidiDocument(levels, bases, paragraphs, n) = bidi
    val+ ScriptItems(items, ni) = scripts
    val+ LineBreakMap(flags, nf) = breaks
in
    mem_bytes_add(
        mem_bytes_add(
            mem_bytes_add(buffer_bytes_n(values), buffer_bytes_n(starts)),
            mem_bytes_add(buffer_bytes_n(ends), buffer_bytes_n(levels))
        ),
        mem_bytes_add(
            mem_bytes_add(
                mem_bytes_add(
                    column_bytes_n(n, sizeof<BidiBaseByte>),
                    column_bytes_n(n, sizeof<int>)
                ),
                mem_bytes_add(buffer_bytes_n(items), buffer_bytes_n(flags))
            ),
            mem_bytes_add(buffer_bytes_n(graphemes), ANALYSIS_OBJECT_ALLOWANCE_BYTES)
        )
    )
end

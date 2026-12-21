#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_row.sats"
staload "data_text/normalization/normalization_pairs.sats"
staload "data_text/normalization/normalization_writer.sats"
staload "data_text/normalization/normalization_bounds.sats"

fun limits{n,i:nat | i <= n} .<n-i>. (
    n: int(n),
    draft: !NormalizationDraft,
    i: int(i),
    max_depth: NormCount,
    max_expansion: NormCount
):<!wrt> @(NormCount, NormCount) =
    if i >= n then
        @(max_depth, max_expansion)
    else let
        val row = normalization_draft_row(draft, i)
    in
        limits(
            n,
            draft,
            normalization_next_index(i, n),
            max(max_depth, row.depth),
            max(max_expansion, row.compatibility)
        )
    end

(* The output holds the header (8 words), n rows, m mapping words and p pairs
   (3 words each): its capacity c covers norm_body(n,m,p) words and is a size (the gate in
   normalization_draft_encode), fixed when it is allocated, so every write below is proven. *)
fn header{c,n,m,p:nat | 4 * norm_body(n,m,p) <= c; c <= SZ_MAX}(
    output: !BufN(c),
    draft: !NormalizationDraft,
    count: int(n),
    mappings: int(m),
    pairs: int(p)
):<!wrt> void = let
    val @(depth, expansion) = limits(count, draft, 0, 1, 3)
    val () = bufn_set32(output, 0, NORMALIZATION_MAGIC)
    val () = bufn_set32(output, 1, NORMALIZATION_VERSION)
    val () = bufn_set32(output, 2, count)
    val () = bufn_set32(output, 3, mappings)
    val () = bufn_set32(output, 4, pairs)
    val () = bufn_set32(output, 5, expansion)
    val () = bufn_set32(output, 6, depth)
in
    bufn_set32(output, 7, 0)
end

fun rows{c,n,m,p,i:nat | 4 * norm_body(n,m,p) <= c; c <= SZ_MAX; i <= n} .<n-i>. (
    n: int(n),
    m: int(m),
    p: int(p),
    draft: !NormalizationDraft,
    output: !BufN(c),
    i: int(i)
):<!wrt> void =
    if i >= n then
        ()
    else let
        val () = normalization_row_write(output, 8 + 9 * i, normalization_draft_row(draft, i))
    in
        rows(n, m, p, draft, output, i + 1)
    end

fun mappings{c,n,m,p,i:nat | 4 * norm_body(n,m,p) <= c; c <= SZ_MAX; i <= m} .<m-i>. (
    n: int(n),
    m: int(m),
    p: int(p),
    draft: !NormalizationDraft,
    output: !BufN(c),
    i: int(i)
):<!wrt> void =
    if i >= m then
        ()
    else let
        val () = bufn_set32(output, 8 + 9 * n + i, normalization_draft_mapping(draft, i))
    in
        mappings(n, m, p, draft, output, i + 1)
    end

fun copy_pairs
    {c,pc,n,m,p,i:nat | 4 * norm_body(n,m,p) <= c; c <= SZ_MAX; 12 * p <= pc; i <= 3 * p}
    .<3*p-i>.
(n: int(n), m: int(m), p: int(p), pairs: !BufN(pc), output: !BufN(c), i: int(i)):<!wrt> void =
    if i >= 3 * p then
        ()
    else let
        val () = bufn_set32(output, 8 + 9 * n + m + i, bufn_get32(pairs, i))
    in
        copy_pairs(n, m, p, pairs, output, i + 1)
    end

fn fill{c,pc,n,m,p:nat | 4 * norm_body(n,m,p) <= c; c <= SZ_MAX; 12 * p <= pc}(
    n: int(n),
    m: int(m),
    p: int(p),
    draft: !NormalizationDraft,
    pairs: !BufN(pc),
    output: !BufN(c)
):<!wrt> void = let
    val () = header(output, draft, n, m, p)
    val () = rows(n, m, p, draft, output, 0)
    val () = mappings(n, m, p, draft, output, 0)
in
    copy_pairs(n, m, p, pairs, output, 0)
end

(* The blob is 4 * norm_body(n,m,p) bytes, a size by the gate below. *)
fn encode_out{pc,n,m,p,b:nat | 12 * p <= pc; b == 4 * norm_body(n,m,p); b <= SZ_MAX}(
    n: int(n),
    m: int(m),
    p: int(p),
    draft: !NormalizationDraft,
    pairs: !BufN(pc),
    size: int(b)
):<1> Buf = let
    val output = bufn_make(size)
    val () = fill(n, m, p, draft, pairs, output)
    val () = bufn_set_len(output, size)
in
    buf_index_close(output)
end

(* The writer's one size gate: a draft whose blob (32 header bytes, 36 per row, 4 per mapping word,
   12 per pair) would pass SZ_MAX is refused here, once, before anything is written. Each part is
   a size by the draft's and the pair table's types, so the sums below fit an int; today's table
   is far below the limit. *)
fn encode_sized{pc,n,m,p:nat | 36 * n <= SZ_MAX; 4 * m <= SZ_MAX; 12 * p <= pc; pc <= SZ_MAX}(
    n: int(n),
    m: int(m),
    p: int(p),
    draft: !NormalizationDraft,
    pairs: !BufN(pc)
):<1> Option_vt(Buf) = let
    val body = 36 * n + 4 * m
in
    if body > SZ_MAX_VALUE - 32 then
        None_vt()
    else if 12 * p > SZ_MAX_VALUE - 32 - body then
        None_vt()
    else
        Some_vt(encode_out(n, m, p, draft, pairs, 32 + body + 12 * p))
end

(* The blob of a valid draft; the pair table is released either way. *)
fn encode_valid{pc,n,m,p:nat | 36 * n <= SZ_MAX; 4 * m <= SZ_MAX; 12 * p <= pc; pc <= SZ_MAX}(
    n: int(n),
    m: int(m),
    p: int(p),
    draft: !NormalizationDraft,
    pairs: BufN(pc)
):<1> Option_vt(Buf) = let
    val bytes = encode_sized(n, m, p, draft, pairs)
    val () = bufn_free(pairs)
in
    if normalization_draft_valid(draft) then
        bytes
    else
        case+ bytes of
        | ~Some_vt(b) => let
                val () = buf_free(b)
            in
                None_vt()
            end
        | ~None_vt() => None_vt()
end

implement normalization_draft_encode(draft) = let
    val n = normalization_draft_count(draft)
    val m = normalization_draft_mappings(draft)
in
    case+ normalization_draft_pairs(draft) of
    | ~DraftPairsRejected() => None_vt()
    | ~DraftPairs(pairs, p) => encode_valid(n, m, p, draft, pairs)
end

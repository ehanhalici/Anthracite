#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_text/source/text_source.sats"
staload "data_text/normalization/normalization_types.sats"
staload "data_text/normalization/normalization_draft.sats"
staload "data_text/normalization/normalization_source.sats"
staload "data_text/normalization/normalization_errors.sats"
#include "foundation/nat_ix.hats"

fun source_line(
    source: !Buf,
    rows: &Buf >> _,
    maps: &Buf >> _,
    p: int,
    finish: int,
    counts: DraftCounts
): DraftCounts = let
    val start = text_skip_space(source, p, finish)
    val comment = ige(start, finish) orelse ieq(buf_peek(source, start), CHAR_HASH)
in
    if comment then
        counts
    else
        normalization_source_row(source, start, finish, rows, maps, counts)
end

fun lines{len,p:nat | p <= len} .<len-p>. (
    len: int(len),
    source: !Buf,
    rows: &Buf >> _,
    maps: &Buf >> _,
    p: int(p),
    counts: DraftCounts
): DraftCounts =
    if p >= len then
        counts
    else let
        val finish = text_line_span(source, p, len)
        val updated = source_line(source, rows, maps, p, finish, counts)
    in
        if not(updated.valid) then
            updated
        else if finish < len then
            lines(len, source, rows, maps, finish + 1, updated)
        else
            updated
    end

fun rejected{c,d:nat}(rows: BufN(c), maps: BufN(d)): NormalizationDraftLoad = let
    val () = bufn_free(rows)
    val () = bufn_free(maps)
in
    DraftRejected(NormSource())
end

(* The columns were grown record by record; their capacities are compared once with the counts. *)
fun draft_of{c,d,n,m:nat}(
    rows: BufN(c),
    maps: BufN(d),
    n: int(n),
    m: int(m)
): NormalizationDraftLoad =
    if bufn_capacity(rows) >= 36 * n then (
        if bufn_capacity(maps) >= 4 * m then
            DraftLoaded(NormalizationDraft(rows, maps, n, m, false))
        else
            rejected(rows, maps)
    ) else
        rejected(rows, maps)

(* A negative source length is no source: rejected (valid=false). *)
fun scan{l:int}(len: int(l), source: !Buf, rows: &Buf >> _, maps: &Buf >> _): DraftCounts =
    if len >= 0 then
        lines(len, source, rows, maps, 0, @{rows = 0, mappings = 0, valid = true})
    else
        @{rows = 0, mappings = 0, valid = false}

(* The counts come from the line scan; a negative one is rejected, never clamped. *)
fun sized{c,d:nat}(rows: BufN(c), maps: BufN(d), counts: DraftCounts): NormalizationDraftLoad =
    case+ nat_ix(counts.rows) of
    | ~None_vt() => rejected(rows, maps)
    | ~Some_vt(n) => (
            case+ nat_ix(counts.mappings) of
            | ~None_vt() => rejected(rows, maps)
            | ~Some_vt(m) => draft_of(rows, maps, n, m)
        )

implement normalization_source(source) = let
    var rows = buf_make(WORD16_MODULUS)
    var maps = buf_make(WORD16_MODULUS)
    val counts = scan(airlock_int(buf_len(source)), source, rows, maps)
    val ri = buf_index_open(rows)
    val mi = buf_index_open(maps)
in
    if counts.valid andalso igt(counts.rows, 0) then
        sized(ri, mi, counts)
    else
        rejected(ri, mi)
end

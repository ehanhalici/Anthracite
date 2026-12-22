#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "airlock.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/editing/doc_source_edit.sats"
staload "data_font/resources/font.sats"
staload "data_font/text/font_text.sats"
staload "data_font/native/ownership/font_source_grapheme.sats"
staload "data_text/grapheme/source_grapheme.sats"

(* The boundaries of the text: offsets of the document. *)
typedef Edges = @{
    previous = Nat,
    lower = Nat,
    upper = Nat,
    next = Nat
}

(* A boundary query the font cannot answer is a rejection (ok = false), not a
   stop: the edit is not applied and the caller falls back. *)
typedef Queried = @(bool, Edges)

(* A boundary is an offset inside the queried span, so a size; moved by the start of the span it
   stays in 32 bits. *)
fn absolute(b: SourceBoundaries, start: Sz):<> Edges =
    @{
        previous = arith_add(start, b.previous),
        lower = arith_add(start, b.lower),
        upper = arith_add(start, b.upper),
        next = arith_add(start, b.next)
    }

(* The end of line `line`: the start of the next one, or the end of the text for the last. *)
fn line_stop{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: Nat):<1> [s:nat] int(s) = let
    val lines = doc_nlines(d)
in
    if line < lines - 1 then
        doc_line_start(d, line + 1)
    else
        doc_text_len(d)
end

macdef NOT_QUERIED = @(false, @{previous = 0, lower = 0, upper = 0, next = 0})

fn line_query{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    line: Nat,
    at: DocPos,
    scratch: &Buf >> _
):<1> Queried = let
    val start = doc_line_start(d, line)
    val stop = line_stop(d, line)
    val n = stop - start
    val offset = at - start
    (* The line as the whole of scratch: the bytes doc_slice_buf took for [start, stop), an end
       past the text cut to it and a start past the end leaving it empty. *)
    val e = min(stop, doc_text_len(d))
    val () = doc_text_range(d, min(start, e), e, scratch)
in
    if n < 0 then
        NOT_QUERIED
    else if offset < 0 then
        NOT_QUERIED
    else
        case+ font_source_grapheme_query(f, scratch, n, offset) of
        | ~None_vt() => NOT_QUERIED
        | ~Some_vt(b) => @(true, absolute(b, start))
end

fn boundaries{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    at: DocPos,
    scratch: &Buf >> _
):<1> Queried = let
    val line = doc_line_of(d, at)
    val q = line_query(f, d, line, at, scratch)
in
    if not(q.0 andalso ieq(at, doc_line_start(d, line))) then
        q
    else if line > 0 then let
        val prev = line_query(f, d, line - 1, at, scratch)
    in
        @(
            prev.0,
            @{previous = prev.1.previous, lower = q.1.lower, upper = q.1.upper, next = q.1.next}
        )
    end else
        q
end

datatype EraseDirection =
      EraseBefore
    | EraseAfter

fn erase_range(d: &Doc >> Doc, direction: EraseDirection, lo: Edges, hi: Edges):<1> void = let
    val c = doc_caret(d)
    val a = doc_anchor(d)
    val start =
        if ine(c, a) orelse ine(lo.lower, lo.upper) then
            lo.lower
        else
            case+ direction of
            | EraseBefore() => lo.previous
            | EraseAfter() => lo.lower
    val stop =
        if ine(c, a) orelse ine(hi.lower, hi.upper) then
            hi.upper
        else
            case+ direction of
            | EraseAfter() => hi.next
            | EraseBefore() => hi.upper
in
    doc_delete_range(d, start, stop)
end

fn erase(f: !Font, d: &Doc >> Doc, direction: EraseDirection, scratch: &Buf >> _):<1> bool = let
    val c = doc_caret(d)
    val a = doc_anchor(d)
    val lo = boundaries(f, d, min(c, a), scratch)
    val hi = boundaries(f, d, max(c, a), scratch)
in
    if lo.0 andalso hi.0 then let
        val () = erase_range(d, direction, lo.1, hi.1)
    in
        true
    end else
        false
end

fn move_caret{nD1,tD1:nat}(d: !DocOf(nD1, tD1), q: Queried, to: Nat):<!ntm,!wrt> bool =
    if q.0 then let
        val () = doc_set_caret_move(d, to)
    in
        true
    end else
        false

fn extend_caret{nD1,tD1:nat}(d: !DocOf(nD1, tD1), q: Queried, to: Nat):<!ntm,!wrt> bool =
    if q.0 then let
        val () = doc_set_caret_extend(d, to)
    in
        true
    end else
        false

fn apply(f: !Font, d: &Doc >> Doc, edit: SourceEdit, scratch: &Buf >> _):<1> bool = let
    val c = doc_caret(d)
    val a = doc_anchor(d)
in
    case+ edit of
    | SourceLeft() => let
            val b = boundaries(f, d, min(c, a), scratch)
        in
            move_caret(d, b, if ine(c, a) then b.1.lower else b.1.previous)
        end
    | SourceRight() => let
            val b = boundaries(f, d, max(c, a), scratch)
        in
            move_caret(d, b, if ine(c, a) then b.1.upper else b.1.next)
        end
    | SourceSelectLeft() => let
            val b = boundaries(f, d, c, scratch)
        in
            extend_caret(d, b, b.1.previous)
        end
    | SourceSelectRight() => let
            val b = boundaries(f, d, c, scratch)
        in
            extend_caret(d, b, b.1.next)
        end
    | SourceBackspace() => erase(f, d, EraseBefore(), scratch)
    | SourceDelete() => erase(f, d, EraseAfter(), scratch)
end

implement doc_source_edit(f, d, edit, scratch) =
    if not(font_text_active(f)) then
        false
    else
        apply(f, d, edit, scratch)

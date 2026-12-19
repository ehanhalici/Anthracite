#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
(* Every + - * / % and unary ~ on int below proves that its result fits (arith_strict). *)
#include "foundation/arith_strict.hats"

staload "airlock.sats"
staload "foundation/arith.sats"
staload "data_ast/document/doc.sats"
staload "data_ast/layout/layout_inline.sats"
#include "data_ast/layout/layout_gate.hats"

macdef CHAR_TAB = 9
macdef CHAR_LF = 10
macdef CHAR_CR = 13
macdef CHAR_SPACE = 32
macdef CHAR_RPAREN = 41
macdef CHAR_STAR = 42
macdef CHAR_PLUS = 43
macdef CHAR_MINUS = 45
macdef CHAR_DOT = 46
macdef CHAR_ZERO = 48
macdef CHAR_NINE = 57
macdef CHAR_GT = 62
macdef CHAR_UPPER_X = 88
macdef CHAR_LBRACKET = 91
macdef CHAR_RBRACKET = 93
macdef CHAR_LOWER_X = 120

(* The walks below stay inside [0, l) with l <= t (the text length): every position is a
   proven index of the text, every step moves it forward, and the measure l - p is the bytes
   left. The limit l is the line end cut to the text (the bytes past it are not there). *)
fn is_digit(c: int):<> bool = c >= CHAR_ZERO andalso c <= CHAR_NINE

(* The first position at or after p holding no digit, or l. *)
fun skip_digits{n,t,p,l:nat | p <= l; l <= t; l <= SZ_MAX} .<l-p>. (
    d: !DocOf(n, t),
    p: int(p),
    l: int(l)
):<!ntm> [q:nat | p <= q; q <= l] int(q) =
    if p >= l then
        p
    else if is_digit(doc_byte_at(d, p)) then
        skip_digits(d, p + 1, l)
    else
        p

(* A list marker: a bullet and a space, so that two bytes at p exist. *)
fn bullet_ahead{n,t,p,l:nat | p < l; l <= t; l <= SZ_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    l: int(l)
):<!ntm> [b:bool | ~b || p + 2 <= l] bool(b) =
    if p + 1 >= l then
        false
    else if doc_byte_at(d, p + 1) = CHAR_SPACE then
        true
    else
        false

(* A task box "[ ] ", "[x] " or "[X] " at p, so that four bytes at p exist. *)
fn task_box_ahead{n,t,p,l:nat | p < l; l <= t; l <= SZ_MAX}(
    d: !DocOf(n, t),
    p: int(p),
    l: int(l)
):<!ntm> [b:bool | ~b || p + 4 <= l] bool(b) =
    if p + 3 >= l then
        false
    else let
        val c1 = doc_byte_at(d, p + 1)
    in
        if doc_byte_at(d, p + 2) = CHAR_RBRACKET
            andalso (c1 = CHAR_SPACE orelse c1 = CHAR_LOWER_X orelse c1 = CHAR_UPPER_X)
            andalso doc_byte_at(d, p + 3) = CHAR_SPACE
        then
            true
        else
            false
    end

(* An ordered marker "1. " or "1) " whose digits end at q: its width, or 0 for none. *)
fn ordered_gap{n,t,q,l:nat | q <= l; l <= t; l <= SZ_MAX}(
    d: !DocOf(n, t),
    q: int(q),
    l: int(l)
):<!ntm> [g:nat | g <= 2; q + g <= l] int(g) =
    if q + 1 >= l then
        0
    else let
        val m = doc_byte_at(d, q)
    in
        if (m = CHAR_DOT orelse m = CHAR_RPAREN) andalso doc_byte_at(d, q + 1) = CHAR_SPACE then
            2
        else
            0
    end

(* The offset after the leading prefix marks, never past ns. *)
fun prefix_end{n,t,p,l:nat | p <= l; l <= t; l <= SZ_MAX} .<l-p>. (
    d: !DocOf(n, t),
    p: int(p),
    ns: int,
    l: int(l)
):<!ntm> [q:nat | p <= q; q <= l] int(q) =
    if p >= l then
        p
    else if p >= ns then
        p
    else let
        val c = doc_byte_at(d, p)
    in
        if c = CHAR_SPACE orelse c = CHAR_TAB orelse c = CHAR_GT then
            prefix_end(d, p + 1, ns, l)
        else if c = CHAR_MINUS orelse c = CHAR_STAR orelse c = CHAR_PLUS then (
            if bullet_ahead(d, p, l) then
                prefix_end(d, p + 2, ns, l)
            else
                p
        ) else if c = CHAR_LBRACKET then (
            if task_box_ahead(d, p, l) then
                prefix_end(d, p + 4, ns, l)
            else
                p
        ) else if not(is_digit(c)) then
            p
        else let
            val q = skip_digits(d, p, l)
            val g = ordered_gap(d, q, l)
        in
            if g > 0 then prefix_end(d, q + g, ns, l) else p
        end
    end

fn is_text_byte(c: int):<> bool =
    not(c = CHAR_SPACE orelse c = CHAR_TAB orelse c = CHAR_LF orelse c = CHAR_CR)

(* Is there non-whitespace source in [p, l)? *)
fun scan_text{n,t,p,l:nat | p <= l; l <= t; l <= SZ_MAX} .<l-p>. (
    d: !DocOf(n, t),
    p: int(p),
    l: int(l)
):<!ntm> bool =
    if p >= l then
        false
    else if is_text_byte(doc_byte_at(d, p)) then
        true
    else
        scan_text(d, p + 1, l)

(* The same outside the widget span [ns, ne): once p reaches the span the walk goes on after
   it, where the span can no longer be met. *)
fun has_text{n,t,p,l:nat | p <= l; l <= t; l <= SZ_MAX} .<l-p>. (
    d: !DocOf(n, t),
    p: int(p),
    ns: int,
    ne: int,
    l: int(l)
):<!ntm> bool =
    if p >= l then
        false
    else if p >= ns andalso p < ne then let
        val q = index_below(l + 1, ne)
    in
        if q >= 0 then scan_text(d, q, l) else false
    end else if is_text_byte(doc_byte_at(d, p)) then
        true
    else
        has_text(d, p + 1, ns, ne, l)

(* The limit of the walk: the line end cut to [0, t]. *)
fn walk_limit{t:nat | t <= SZ_MAX}(t: int(t), en: int):<> [l:nat | l <= t; l <= SZ_MAX] int(l) = let
    val g = index_below(t + 1, en)
in
    if g >= 0 then g else if en < 0 then 0 else t
end

implement embed_is_inline(d, st, en, ns, ne) = let
    val l = walk_limit(doc_text_len(d), en)
    val p = index_below(l + 1, st)
in
    if p >= 0 then
        has_text(d, prefix_end(d, p, ns, l), ns, ne, l)
    else
        false
end

(* What the fold tests share: a small note with a folded heading, the edits and the checks. The place
   a fold must have is always looked up in the text the edit left (the byte where the heading's line
   starts), never taken from the fold table. The includer staloads mem, airlock, os/cstr and doc. *)
#ifndef ANTHRACITE_FOLD_CHECKS_HATS
#define ANTHRACITE_FOLD_CHECKS_HATS

typedef Bit = [b:nat | b <= 1] int(b)

typedef Place = [p:int | ~1 <= p; p <= SZ_MAX] int(p)

#define SOURCE "# Ust\nust govde\n## Hedef\nhedef govde\n# Son\nson govde\n"

#define TWO_HEADINGS "# Ust\n## Hedef\nhedef govde\n# Son\nson govde\n"

#define TARGET "## Hedef\n"

fn line_opens(b: !Buf, p: Sz): bool = p = 0 orelse buf_byte_is(b, p - 1, CHAR_LF)

(* The start of the line that begins with mark, skipping the first `skip` such lines; ~1: none. *)
fun place_from{n,i:nat | i <= n; n <= SZ_MAX} .<n-i>. (
    b: !Buf,
    n: int(n),
    i: int(i),
    mark: string,
    skip: Nat
): Place =
    if i >= n then
        ~1
    else if line_opens(b, i) andalso buf_has_str_at(b, i, mark) then (
        if skip = 0 then
            i
        else
            place_from(b, n, i + 1, mark, skip - 1)
    ) else
        place_from(b, n, i + 1, mark, skip)

fun place_in(b: !Buf, mark: string, skip: Nat): Place = let
    val n = buf_len(b)
in
    place_from(b, n, 0, mark, skip)
end

fun place_of{n,t:nat}(d: !DocOf(n, t), mark: string, skip: Nat): Place = let
    var b = buf_make(64)
    val () = doc_text(d, b)
    val r = place_in(b, mark, skip)
    val () = buf_free(b)
in
    r
end

(* The place of a line the test itself wrote. *)
fun at_line{n,t:nat}(d: !DocOf(n, t), mark: string): DocPos = let
    val p = place_of(d, mark, 0)
in
    if p >= 0 then
        p
    else let
        val () = println!("event=fold_edit status=failed reason=line_missing line=", mark)
    in
        exit(1)
    end
end

fun put(d: &Doc >> Doc, s: string): void =
    case+ strlen_of(s) of
    | ~StrlenFits(n) => doc_insert(d, c_str_ptr(s), n)
    | ~StrlenTooLong() => ()

fun put_at(d: &Doc >> Doc, at: DocPos, s: string): void = let
    val () = doc_set_caret_move(d, at)
in
    put(d, s)
end

fun select{n,t:nat}(d: !DocOf(n, t), a: DocPos, b: DocPos): void = let
    val () = doc_set_caret_move(d, a)
in
    doc_set_caret_extend(d, b)
end

fun fold_line{n,t:nat}(d: !DocOf(n, t), mark: string, skip: Nat): void = let
    val p = place_of(d, mark, skip)
in
    if p >= 0 then fold_add(d, p) else ()
end

fun open_with(text: string, mark: string, skip: Nat): Doc = let
    var d: Doc = doc_open()
    val () = put(d, text)
    val () = fold_line(d, mark, skip)
    val () = doc_compute_foldability(d)
in
    d
end

fun open_folded(): Doc = open_with(SOURCE, TARGET, 0)

(* The folded line is the marked one, it is the only fold, and the line below it is hidden. *)
fun folded_wrong{n,t:nat}(d: !DocOf(n, t), name: string, mark: string, skip: Nat): Bit = let
    val p = place_of(d, mark, skip)
in
    if p < 0 then let
        val () = println!("event=fold_edit case=", name, " status=failed reason=heading_missing")
    in
        1
    end else let
        val has = fold_has(d, p)
        val folds = fold_count(d)
        val hidden = doc_is_line_hidden(d, doc_line_of(d, p) + 1)
        val ok = has andalso folds = 1 andalso hidden = 1
        val () = println!(
            "event=fold_edit case=",
            name,
            " heading=",
            p,
            " folded=",
            has,
            " folds=",
            folds,
            " body_hidden=",
            hidden,
            " ok=",
            ok
        )
    in
        if ok then 0 else 1
    end
end

fun target_wrong{n,t:nat}(d: !DocOf(n, t), name: string): Bit = folded_wrong(d, name, TARGET, 0)

fun folds_left_wrong{n,t:nat}(d: !DocOf(n, t), name: string, want: Nat): Bit = let
    val folds = fold_count(d)
    val ok = folds = want
    val () = println!("event=fold_edit case=", name, " folds=", folds, " want=", want, " ok=", ok)
in
    if ok then 0 else 1
end

(* The fold after the edit, after its undo and after its redo; the document is released. *)
fun edit_undo_redo(d: Doc, edited: string, undone: string, redone: string): natLte(3) = let
    var d = d
    val e1 = target_wrong(d, edited)
    val () = doc_undo(d)
    val e2 = target_wrong(d, undone)
    val () = doc_redo(d)
    val e3 = target_wrong(d, redone)
    val () = pending_work_publish(doc_free(d))
in
    e1 + e2 + e3
end

#endif

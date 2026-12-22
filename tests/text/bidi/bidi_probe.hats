staload "mem.sats"
staload "airlock.sats"
staload "data_text/bidi/bidi_types.sats"
staload "data_text/bidi/bidi_line.sats"
staload "data_text/bidi/bidi_document.sats"

(* Test probes: a position that is data is compared with the count of the owner first; outside it the
   probe answers a value no expectation contains (-99 / false), so the test reports a failure.
   Include after staload "mem.sats", "airlock.sats" and the bidi interfaces. *)
fun probe_level{w,m:nat}(work: !BidiWorkAt(w, m), i: int): int = let
    val n = bidi_count(work)
    val k = airlock_int(i)
in
    if k < 0 then
        ~99
    else if k >= n then
        ~99
    else
        bidi_level_at(work, k)
end

fun probe_match{w,m:nat}(work: !BidiWorkAt(w, m), i: int): int = let
    val n = bidi_count(work)
    val k = airlock_int(i)
in
    if k < 0 then
        ~99
    else if k >= n then
        ~99
    else
        bidi_match_at(work, k)
end

fun probe_is_ltr{w,m:nat}(work: !BidiWorkAt(w, m), i: int): bool = let
    val n = bidi_count(work)
    val k = airlock_int(i)
in
    if k < 0 then
        false
    else if k >= n then
        false
    else
        bidi_class_is_ltr(bidi_current_at(work, k))
end

fun probe_not_ltr{w,m:nat}(work: !BidiWorkAt(w, m), i: int): bool = let
    val n = bidi_count(work)
    val k = airlock_int(i)
in
    if k < 0 then
        false
    else if k >= n then
        false
    else
        not(bidi_class_is_ltr(bidi_current_at(work, k)))
end

fun probe_order{t:nat}(order: !BidiOrderOf(t), i: int): int = let
    val value = bidi_order_read(order, airlock_int(i))
in
    if value >= 0 then value else ~99
end

fun probe_doc_level{n:nat}(document: !BidiDocumentOf(n), i: int): int = let
    val c = bidi_document_count(document)
    val k = airlock_int(i)
in
    if k < 0 then
        ~99
    else if k >= c then
        ~99
    else
        bidi_document_level_at(document, k)
end

fun probe_doc_base{n:nat}(document: !BidiDocumentOf(n), i: int): int = let
    val c = bidi_document_count(document)
    val k = airlock_int(i)
in
    if k < 0 then
        ~99
    else if k >= c then
        ~99
    else
        bidi_document_base_at(document, k)
end

fun probe_doc_end{n:nat}(document: !BidiDocumentOf(n), i: int): int = let
    val c = bidi_document_count(document)
    val k = airlock_int(i)
in
    if k < 0 then
        ~99
    else if k >= c then
        ~99
    else
        bidi_document_paragraph_end_at(document, k)
end

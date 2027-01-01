(* ---- The beginning of a note on its card (application note_cards.hats) ---- *)

fn card_page_free(page: CardPage):<1> PendingWork =
    case+ page of
    | ~CardPageNone() => pending_work_none()
    | ~CardPageHeld(d, text, _) => let
            val () = buf_free(text)
        in
            doc_free(d)
        end

implement card_name_free(name) = let
    fun loop{n:nat} .<n>. (lines: CardLines(n)):<1> void =
        case+ lines of
        | ~CardLinesNil() => ()
        | ~CardLinesCons(_, plan, rest) => let
                val () = font_span_dispose(plan)
            in
                loop(rest)
            end
in
    case+ name of
    | ~CardNameNone() => ()
    | ~CardNameHeld(text, _, _, _, lines) => let
            val () = buf_free(text)
        in
            loop(lines)
        end
end

implement card_pages_free(pages) = let
    fun loop{n:nat} .<n>. (pages: CardPages(n), work: &PendingWork >> _):<1> void =
        case+ pages of
        | ~CardPagesNil() => ()
        | ~CardPagesCons(name, page, rest) => let
                val () = card_name_free(name)
                val () = pending_work_join(work, card_page_free(page))
            in
                loop(rest, work)
            end

    var work: PendingWork = pending_work_none()
    val () = loop(pages, work)
in
    work
end

fn card_page_is(page: !CardPage, text: !Buf, md: Toggle):<1> bool =
    case+ page of
    | CardPageNone() => false
    | CardPageHeld(d, old, _) =>
        buf_len(old) = buf_len(text)
            andalso buffer_equal_from(old, text, 0)
            andalso is_on(doc_is_md(d)) = is_on(md)

fn card_page_make(text: !Buf, md: Toggle):<1> CardPage = let
    var d: Doc = doc_open()
    val () = doc_set_md(d, md)
    (* as a note in a box: what it embeds embeds less *)
    val () = doc_set_embed_level(d, 1)
    val () = doc_insert_buf(d, text)
    var kept: Buf = buf_make(max(4, buf_len(text)))
    val () = buffer_append_all(kept, text)
in
    CardPageHeld(d, kept, @{laid = PeekAsking, width = 0, lh = 0})
end

(* The layout drawn last had all its answers and was this wide and this tall a line. *)
fn card_laid_current(laid: CardLaid, width: PxNat, lh: PxSumNat):<> bool =
    case+ laid.laid of
    | PeekAsking() => false
    | PeekAnswered() => laid.width = width andalso laid.lh = lh

implement draw_card_page(f, r, text, md, page, x, y, w, h, vault, c, scratch) = let
    val () =
        if card_page_is(page, text, md) then
            ()
        else let
            val old = page
            val () = page := card_page_make(text, md)
        in
            cache_doc_work_add(c, card_page_free(old))
        end
in
    case+ page of
    | CardPageNone() => ()
    | @CardPageHeld(d, _, laid) => let
            val lh: PxSumNat = font_pane_document_line_px(f, font_line_h(f))
            val state = work_state(c)
            val () = work_set_scope(c, read_view_scope(d, state.enabled, 0LL, h, lh))
            val () =
                if card_laid_current(laid, w, lh) then
                    ()
                else let
                    (* why: a card shows the top, however high the whole is *)
                    val _ = prepare_document_layout(f, d, c, r, vault, lh, w, ViewRead)
                    val now: PeekLaidState =
                        if cache_memo_unanswered(c) then
                            PeekAsking()
                        else
                            PeekAnswered()
                in
                    laid := @{laid = now, width = w, lh = lh}
                end
            (* no line is cut through: the rows of plain text end with the card's *)
            val cut = arith_nmod(h, max(1, lh))
            val (pf_clip | outer) = rend_clip_push(r, x, y, w, max(0, h - cut))
            (* the room above a heading parts it from the text before, of which a card has none *)
            val skip = doc_heading_line_top_pad(0, doc_line_heading_kind(d, 0))
            val view: ReadViewAt(1) = @{
                level = 1,
                x = x,
                y = y,
                w = w,
                h = h,
                scroll = llint_of_int(skip),
                column = @{x = x, w = w},
                lh = lh
            }
            val () =
                draw_read_view(f, r, d, view, ReadSelectionNone(), vault, c, scratch, ViewRead, ~1)
            val () = rend_clip_pop(pf_clip | r, outer)
            val () = work_set_scope(c, state.scope)
        in
            fold@(page)
        end
end

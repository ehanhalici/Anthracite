(* The frames of harnesses that drive the renderer directly. The renderer does not read: what it
   needs from outside is a request in the cache's memo, which the program's shell answers around
   each frame (src/ui_workspace/application/render_effects.dats). A harness plays that shell
   with its own capability (tests may open one): the memo is refreshed before a frame, and
   while the frame made requests they are answered and the frame is drawn again. *)
staload "ingress/ingress.sats"
staload "ui_workspace/tabs/ui_tab.sats"
staload "ui_workspace/application/render_effects.sats"
staload "core_runtime/work_publish.sats"
staload "foundation/pixel.sats"
staload "foundation/doc_pixel.sats"
staload _ = "foundation/doc_pixel.dats"
staload "airlock.sats"

macdef TEST_FRAME_PASSES = 64

(* A test's own number as a scroll (0 for a negative one) and as a pane height (0 to PX_MAX). *)
fun test_scroll(v: int): DocY = let
    val s = llint_of_any_int(v)
in
    if s > 0LL then s else 0LL
end

fun test_pane(v: int): PxNat = let
    val h = llint_of_any_int(v)
in
    if h <= 0LL then
        0
    else if h <= 16777216LL then
        int_of_llint(h)
    else
        16777216
end

(* prepare_document_layout as a frame of the program makes it (the shell's render_prepare). *)
fun test_prepare{nD1,tD1:nat}(
    f: !Font,
    d: !DocOf(nD1, tD1),
    cache: &Cache >> _,
    r: !Rend,
    vault: !Buf,
    lh: PxSumNat,
    width: PxNat,
    mode: ViewMode
): int = let
    val (pf | ()) = ingress_open()
    val height = render_prepare(pf | f, d, cache, r, vault, lh, width, mode)
    prval () = ingress_close(pf)
in
    docpx_offset(height, 0LL)
end

fun test_draw_walk{nD1,tD1:nat}{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: PxNat,
    scroll: DocY,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
): void = let
    val () = draw_doc(f, r, d, ox, oy, pw, ph, scroll, lh, vault, cache, scratch, mode)
in
    if left = 0 then
        ()
    else if render_settle(pf | cache) then let
        val () = rend_begin(r, 640, 480)
    in
        test_draw_walk(
            pf | left - 1,
            f,
            r,
            d,
            ox,
            oy,
            pw,
            ph,
            scroll,
            lh,
            vault,
            cache,
            scratch,
            mode
        )
    end else
        ()
end

(* draw_doc as a frame of the program draws it: the pane is drawn again with what it asked. *)
fun test_draw_doc{nD1,tD1:nat}(
    f: !Font,
    r: !Rend,
    d: !DocOf(nD1, tD1),
    ox: PxSumNat,
    oy: WindowY,
    pw: Px,
    ph: int,
    scroll: int,
    lh: PxSumNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
): void = let
    val (pf | ()) = ingress_open()
    val () = render_refresh(pf | cache)
    val () = test_draw_walk(
        pf | TEST_FRAME_PASSES,
        f,
        r,
        d,
        ox,
        oy,
        pw,
        test_pane(ph),
        test_scroll(scroll),
        lh,
        vault,
        cache,
        scratch,
        mode
    )
    prval () = ingress_close(pf)
    val () = doc_work_publish(d)
in
    pending_work_publish(cache_doc_work_take(cache))
end

fun test_focus_walk{n:nat} .<n>. (
    pf: !Ingress | left: int(n),
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
): Tabs = let
    val drawn = draw_focus(f, r, ts, idx, ox, oy, pw, ph, lh, vault, cache, scratch, mode)
in
    if left = 0 then
        drawn
    else if render_settle(pf | cache) then let
        val () = rend_begin(r, 640, 480)
    in
        test_focus_walk(
            pf | left - 1,
            f,
            r,
            drawn,
            idx,
            ox,
            oy,
            pw,
            ph,
            lh,
            vault,
            cache,
            scratch,
            mode
        )
    end else
        drawn
end

(* draw_focus as a frame of the program draws it. *)
fun test_draw_focus(
    f: !Font,
    r: !Rend,
    ts: Tabs,
    idx: TabIx,
    ox: PxSumNat,
    oy: WindowY,
    pw: PxNat,
    ph: PxPos,
    lh: PxNat,
    vault: !Buf,
    cache: &Cache >> _,
    scratch: &Buf >> _,
    mode: ViewMode
): Tabs = let
    val (pf | ()) = ingress_open()
    val () = render_refresh(pf | cache)
    val drawn = test_focus_walk(
        pf | TEST_FRAME_PASSES,
        f,
        r,
        ts,
        idx,
        ox,
        oy,
        pw,
        ph,
        lh,
        vault,
        cache,
        scratch,
        mode
    )
    prval () = ingress_close(pf)
in
    drawn
end

(* cache_embed_navigation with the answer of the link's resolution. *)
fun test_embed_navigation(
    cache: &Cache >> _,
    vault: !Buf,
    path: &Buf >> _,
    anchor: &Buf >> _
): EmbedNavigationKind = let
    val (pf | ()) = ingress_open()
    val kind = render_embed_navigation(pf | cache, vault, path, anchor)
    prval () = ingress_close(pf)
in
    kind
end

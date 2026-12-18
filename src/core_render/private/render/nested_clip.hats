macdef RENDER_CLIP_WORDS = 4
macdef RENDER_CLIP_BYTES = 16
macdef RENDER_CLIP_X = 0
macdef RENDER_CLIP_Y = 1
macdef RENDER_CLIP_WIDTH = 2
macdef RENDER_CLIP_HEIGHT = 3

(* A plain int of a clip, indexed by its 32-bit range: the same value, read once where it enters
   the typed intersection. *)
fn clip_word(v: int):<> I32 = int_of_llint(llint_of_any_int(v))

(* The end of a clip along an axis, start + extent, in 64 bits. A negative extent draws nothing:
   the clip end never precedes its start. *)
fn clip_end{s,e:int | I32_MIN <= s; s <= I32_MAX; e <= I32_MAX}(
    start: int(s),
    extent: int(e)
):<> [r:int | r == s + max(0,e)] llint(r) =
    (* clamp: a negative extent draws nothing: the clip end never precedes its start *)
    llint_add(llint_of_int(start), llint_of_int(max(0, extent)))

(* The earlier of two ends. *)
fn llint_earlier{a,b:int}(
    a: llint(a),
    b: llint(b)
):<> [f:int | f <= a; f <= b; f == a || f == b] llint(f) = if a < b then a else b

(* The length of the overlap of two clips along an axis, from the later start to the earlier end;
   0 when they do not meet. It is at most either extent, so it is an int. *)
fn clip_overlap
    {ps,pe,cs,ce:int |
        I32_MIN <= ps;
        ps <= I32_MAX;
        I32_MIN <= cs;
        cs <= I32_MAX;
        pe <= I32_MAX;
        ce <= I32_MAX
    }
(
    parent_start: int(ps),
    parent_extent: int(pe),
    child_start: int(cs),
    child_extent: int(ce)
):<> [r:nat | r <= I32_MAX] int(r) = let
    val a = clip_end(parent_start, parent_extent)
    val b = clip_end(child_start, child_extent)
    val finish = llint_earlier(a, b)
    val extent = llint_sub(finish, llint_of_int(max(parent_start, child_start)))
in
    if extent <= 0LL then 0 else int_of_llint(extent)
end

implement render_clip_intersection(parent, child) = let
    val px = clip_word(parent.x)
    val py = clip_word(parent.y)
    val pw = clip_word(parent.width)
    val ph = clip_word(parent.height)
    val cx = clip_word(child.x)
    val cy = clip_word(child.y)
    val cw = clip_word(child.width)
    val ch = clip_word(child.height)
in
    @{
        x = max(px, cx),
        y = max(py, cy),
        width = clip_overlap(px, pw, cx, cw),
        height = clip_overlap(py, ph, cy, ch)
    }
end

(* The stack top is the last 4 words; with fewer than 4 words the stack is
   empty and the fallback (the whole viewport) is the clip in force. *)
fun clip_top_at{c:nat}(clips: !BufN(c), fallback: RenderClip): RenderClip = let
    val w = bufn_len(clips) / WORD32_BYTES
in
    if w >= 4 then
        @{
            x = bufn_get32(clips, w - 4 + 0),
            y = bufn_get32(clips, w - 4 + 1),
            width = bufn_get32(clips, w - 4 + 2),
            height = bufn_get32(clips, w - 4 + 3)
        }
    else
        fallback
end

fun clip_top(clips: &Buf >> _, fallback: RenderClip): RenderClip = let
    val () = buf_index_var(clips)
    val top = clip_top_at(clips, fallback)
    val () = buf_unindex_var(clips)
in
    top
end

(* The stack grows to hold one more clip (bufn_reserve proves the 4 words fit). *)
fun clip_store(clips: &Buf >> _, clip: RenderClip): void = let
    val () = buf_index_var(clips)
    val length = bufn_len(clips)
    val () = bufn_reserve(clips, length + RENDER_CLIP_BYTES)
    val w = length / WORD32_BYTES
    val () = bufn_set32(clips, w + 0, clip.x)
    val () = bufn_set32(clips, w + 1, clip.y)
    val () = bufn_set32(clips, w + 2, clip.width)
    val () = bufn_set32(clips, w + 3, clip.height)
    val () = bufn_set_len(clips, length + RENDER_CLIP_BYTES)
in
    buf_unindex_var(clips)
end

(* The scissor's bottom edge from the bottom of the surface: height - y - extent, in 64 bits. A value
   past an end of the int range stops there (clamp: the edge of a clip outside every surface). *)
fn scissor_bottom(height: int, clip: RenderClip):<> I32 = let
    val edge = llint_sub(
        llint_sub(llint_of_any_int(height), llint_of_any_int(clip.y)),
        llint_of_any_int(clip.height)
    )
    val lowest = llint_sub(0LL, 2147483648LL)
in
    if edge < lowest then
        int_of_llint(lowest)
    else if edge > 2147483647LL then
        2147483647
    else
        int_of_llint(edge)
end

fun clip_apply(height: int, clip: RenderClip): void = let
    val () = glEnable(GL_SCISSOR_TEST)
in
    glScissor(clip.x, scissor_bottom(height, clip), clip.width, clip.height)
end

implement rend_clip_push(r, x, y, width, height) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val parent = clip_top(s.clips, @{x = 0, y = 0, width = s.vw, height = s.vh})
    val clip = render_clip_intersection(parent, @{x = x, y = y, width = width, height = height})
    val () = clip_store(s.clips, clip)
    val () = clip_apply(s.vh, clip)
in
    fold@(r)
end

(* Popping an empty clip stack leaves it empty (no clip, scissor off): the
   stack is a total function of its length. *)
fun clip_drop_open{n:nat}(clips: !BufN(n)): void = let
    val length = bufn_len(clips)
in
    if length >= RENDER_CLIP_BYTES then
        bufn_set_len(clips, length - RENDER_CLIP_BYTES)
    else
        bufn_set_len(clips, 0)
end

fun clip_drop(clips: &Buf >> _): void = let
    val () = buf_index_var(clips)
    val () = clip_drop_open(clips)
in
    buf_unindex_var(clips)
end

implement rend_clip_pop(r) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val () = clip_drop(s.clips)
    val () =
        if buf_len(s.clips) > 0 then
            clip_apply(s.vh, clip_top(s.clips, @{x = 0, y = 0, width = s.vw, height = s.vh}))
        else
            glDisable(GL_SCISSOR_TEST)
in
    fold@(r)
end

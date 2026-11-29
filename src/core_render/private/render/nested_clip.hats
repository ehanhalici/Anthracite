macdef RENDER_CLIP_WORDS = 4
macdef RENDER_CLIP_BYTES = 16
macdef RENDER_CLIP_X = 0
macdef RENDER_CLIP_Y = 1
macdef RENDER_CLIP_WIDTH = 2
macdef RENDER_CLIP_HEIGHT = 3

fun clip_end(start: int, extent: int): llint =
    (* clamp: a negative extent draws nothing: the clip end never precedes its start *)
    g0int2int_int_llint(start) + g0int2int_int_llint(imax(0, extent))

fun clip_extent(start: int, a: llint, b: llint): int = let
    val finish = if a < b then a else b
    val extent = finish - g0int2int_int_llint(start)
in
    if extent <= 0LL then 0 else airlock_i32(extent)
end

implement render_clip_intersection(parent, child) = let
    val x = imax(parent.x, child.x)
    val y = imax(parent.y, child.y)
in
    @{
        x = x,
        y = y,
        width = clip_extent(x, clip_end(parent.x, parent.width), clip_end(child.x, child.width)),
        height = clip_extent(y, clip_end(parent.y, parent.height), clip_end(child.y, child.height))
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

fun clip_apply(height: int, clip: RenderClip): void = let
    val () = glEnable(GL_SCISSOR_TEST)
in
    glScissor(clip.x, isub(isub(height, clip.y), clip.height), clip.width, clip.height)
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
        if igt(buf_len(s.clips), 0) then
            clip_apply(s.vh, clip_top(s.clips, @{x = 0, y = 0, width = s.vw, height = s.vh}))
        else
            glDisable(GL_SCISSOR_TEST)
in
    fold@(r)
end

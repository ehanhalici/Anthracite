(* The end of a clip along an axis, start + extent, in 64 bits. A negative extent draws nothing:
   the clip end never precedes its start. *)
fn clip_end{s,e:int | ~DRAW_PLACE_MAX <= s; s <= DRAW_PLACE_MAX; e <= WINDOW_Y_MAX}(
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
   0 when they do not meet. It is at most the parent's extent. *)
fn clip_overlap
    {ps,pe,cs,ce:int |
        ~DRAW_PLACE_MAX <= ps;
        ps <= DRAW_PLACE_MAX;
        ~DRAW_PLACE_MAX <= cs;
        cs <= DRAW_PLACE_MAX;
        0 <= pe;
        pe <= PX_MAX;
        ce <= WINDOW_Y_MAX
    }
(
    parent_start: int(ps),
    parent_extent: int(pe),
    child_start: int(cs),
    child_extent: int(ce)
):<> [r:nat | r <= pe] int(r) = let
    val a = clip_end(parent_start, parent_extent)
    val b = clip_end(child_start, child_extent)
    val finish = llint_earlier(a, b)
    val extent = llint_sub(finish, llint_of_int(max(parent_start, child_start)))
in
    if extent <= 0LL then 0 else int_of_llint(extent)
end

implement render_clip_intersection(parent, child) =
    @{
        x = max(parent.x, child.x),
        y = max(parent.y, child.y),
        width = clip_overlap(parent.x, parent.width, child.x, child.width),
        height = clip_overlap(parent.y, parent.height, child.y, child.height)
    }

fn clips_make():<1> ClipStack =
    ClipStack(
        mem_array_make_elt<RenderClipBox>(
            i2sz(RENDER_CLIP_INITIAL_COUNT),
            @{x = 0, y = 0, width = 0, height = 0}
        ),
        i2sz(RENDER_CLIP_INITIAL_COUNT),
        i2sz(0)
    )

fn clips_free(clips: ClipStack):<1> void = let
    val+ ~ClipStack(boxes, room, count) = clips
in
    mem_array_free<RenderClipBox>(boxes, room)
end

fn clips_clear(clips: !ClipStack):<!wrt> void = let
    val+ @ClipStack(boxes, room, count) = clips
    val () = count := i2sz(0)
in
    fold@(clips)
end

(* The clip in force: the last one pushed, the whole viewport when there is none. *)
fn clips_top(clips: !ClipStack, viewport: RenderClipBox):<> RenderClipBox = let
    val+ ClipStack(boxes, room, count) = clips
in
    if count > i2sz(0) then
        arrayptr_get_at<RenderClipBox>(boxes, pred(count))
    else
        viewport
end

fn clips_empty(clips: !ClipStack):<> bool = let
    val+ ClipStack(boxes, room, count) = clips
in
    count = i2sz(0)
end

(* The stack grows to twice its room when it is full. *)
fn clips_push(clips: !ClipStack, clip: RenderClipBox):<1> void = let
    val+ @ClipStack(boxes, room, count) = clips
    val n = count
in
    if n < room then let
        val () = arrayptr_set_at<RenderClipBox>(boxes, n, clip)
        val () = count := succ(n)
    in
        fold@(clips)
    end else let
        val m = room
        val () = mem_array_admit(m + m)
        val () = boxes := mem_array_grow<RenderClipBox>(boxes, m, m + m, clip)
        val () = room := m + m
        val () = count := succ(n)
    in
        fold@(clips)
    end
end

(* Popping an empty clip stack leaves it empty (no clip, scissor off): the
   stack is a total function of its length. *)
fn clips_pop(clips: !ClipStack):<!wrt> void = let
    val+ @ClipStack(boxes, room, count) = clips
    val n = count
in
    if n > i2sz(0) then let
        val () = count := pred(n)
    in
        fold@(clips)
    end else
        fold@(clips)
end

(* The scissor's origin is the bottom left of the surface: height pixels up from the top, less the
   clip's top and extent. *)
fn clip_apply(height: PxPos, clip: RenderClipBox):<1> void = let
    val () = glEnable(GL_SCISSOR_TEST)
in
    glScissor(clip.x, height - clip.y - clip.height, clip.width, clip.height)
end

fn viewport_box(width: PxPos, height: PxPos):<> RenderClipBox =
    @{x = 0, y = 0, width = width, height = height}

implement rend_clip_push(r, x, y, width, height) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val parent = clips_top(s.clips, viewport_box(s.vw, s.vh))
    val clip = render_clip_intersection(parent, @{x = x, y = y, width = width, height = height})
    val () = clips_push(s.clips, clip)
    val () = clip_apply(s.vh, clip)
in
    fold@(r)
end

implement rend_clip_pop(r) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val () = clips_pop(s.clips)
    val () =
        if clips_empty(s.clips) then
            glDisable(GL_SCISSOR_TEST)
        else
            clip_apply(s.vh, clips_top(s.clips, viewport_box(s.vw, s.vh)))
in
    fold@(r)
end

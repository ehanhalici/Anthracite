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

implement render_clip_intersection(parent, child) = let
    val x = max(parent.x, child.x)
    val y = max(parent.y, child.y)
    val width = clip_overlap(parent.x, parent.width, child.x, child.width)
    val height = clip_overlap(parent.y, parent.height, child.y, child.height)
in
    @{x = x, y = y, width = width, height = height}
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

fn clip_is(a: RenderClipBox, b: RenderClipBox):<> bool =
    a.x = b.x andalso a.y = b.y andalso a.width = b.width andalso a.height = b.height

(* The whole viewport needs no scissor. *)
fn clip_in_force(width: PxPos, height: PxPos, clip: RenderClipBox):<1> void =
    if clip_is(clip, viewport_box(width, height)) then
        glDisable(GL_SCISSOR_TEST)
    else
        clip_apply(height, clip)

implement rend_clip_push(r, x, y, width, height) = let
    val () = rend_flush(r)
    val+ @REND(s) = r
    val parent = s.clip
    val clip = render_clip_intersection(parent, @{x = x, y = y, width = width, height = height})
    val () = s.clip := clip
    val () = clip_in_force(s.vw, s.vh, clip)
in
    fold@(r);
    (ClipOpened() | parent)
end

implement rend_clip_pop(pf | r, parent) = let
    prval ClipOpened() = pf
    val () = rend_flush(r)
    val+ @REND(s) = r
    val () = s.clip := parent
    val () = clip_in_force(s.vw, s.vh, parent)
in
    fold@(r)
end

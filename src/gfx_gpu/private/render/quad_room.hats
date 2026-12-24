(* The float of an integer sum or difference, taken in double: both operands are exact in a
   double, so the result is the one of the int operation without its overflow. *)
fun f_sum(a: RectTop, b: WindowY): float = anth_d2f(n_i2d(a) + n_i2d(b))

fun f_sum3(a: DrawPlace, b: WindowY, c: WindowH): float = anth_d2f(n_i2d(a) + n_i2d(b) + n_i2d(c))

fun f_diff(a: DrawPlace, b: WindowH): float = anth_d2f(n_i2d(a) - n_i2d(b))

fun i2f(i: RectTop): float = anth_d2f(n_i2d(i))

(* A clip as its edges in vertex coordinates. *)
fn quad_room(clip: RenderClipBox): QuadRoom =
    @{
        left = i2f(clip.x),
        top = i2f(clip.y),
        right = f_sum(clip.x, clip.width),
        bottom = f_sum(clip.y, clip.height)
    }

(* What the scissor set in GL and the clip in force both leave: a quad inside it is drawn the same
   under either, so it joins the batch as it is. *)
fn shared_room(scissor: RenderClipBox, clip: RenderClipBox): QuadRoom =
    quad_room(render_clip_intersection(
        scissor,
        @{x = clip.x, y = clip.y, width = clip.width, height = clip.height}
    ))

(* No quad is queued: every clip holds all of them. *)
macdef REACH_LOW = 1000000000

fn reach_none(): QuadRoom =
    @{
        left = i2f(REACH_LOW),
        top = i2f(REACH_LOW),
        right = i2f(~REACH_LOW),
        bottom = i2f(~REACH_LOW)
    }

fn reach_join(a: QuadRoom, b: QuadRoom): QuadRoom =
    @{
        left = min(a.left, b.left),
        top = min(a.top, b.top),
        right = max(a.right, b.right),
        bottom = max(a.bottom, b.bottom)
    }

fn reach_within(a: QuadRoom, b: QuadRoom): bool =
    a.left >= b.left andalso a.top >= b.top andalso a.right <= b.right andalso a.bottom <= b.bottom

(* The clip in force changes without a draw call: the quads in the batch stay under the scissor they
   were admitted for, and the next quad that crosses the clip's edge moves the scissor. *)
fn clip_enter(r: !Rend, clip: RenderClipBox): void = let
    val+ @REND(s) = r
    val () =
        if s.nvert > 0 then
            s.reach := reach_join(s.reach, quad_room(s.clip))
        else
            s.reach := reach_none()
    val () = s.clip := clip
    val () = s.room := shared_room(s.scissor, clip)
in
    fold@(r)
end

implement rend_clip_push(r, x, y, width, height) = let
    val+ @REND(s) = r
    val parent = s.clip
    val () = fold@(r)
    val clip = render_clip_intersection(parent, @{x = x, y = y, width = width, height = height})
    val () = clip_enter(r, clip)
in
    (ClipOpened() | parent)
end

implement rend_clip_pop(pf | r, parent) = let
    prval ClipOpened() = pf
in
    clip_enter(r, parent)
end

(* The batch can wait for a scissor on the clip in force when that cuts none of its quads. *)
fn batch_fits(r: !Rend, edges: QuadRoom): bool = let
    val+ @REND(s) = r
    val fits =
        s.nvert = 0
            orelse (
                case+ s.hold of
                | BatchLoose() => reach_within(s.reach, edges)
                | BatchCut() => false
            )
    val () = fold@(r)
in
    fits
end

(* The clip in force becomes the scissor; a batch it would cut is drawn first, under the scissor its
   quads were admitted for. A clip change costs at most one draw call, and only when quads wait. *)
fn scissor_move(r: !Rend, clip: RenderClipBox, edges: QuadRoom): void = let
    val () = if batch_fits(r, edges) then () else rend_flush(r)
    val+ @REND(s) = r
    val () = s.scissor := clip
    val () = s.room := edges
    val () = gpu_scissor(s.dev, s.vw, s.vh, clip)
in
    fold@(r)
end

(* How a quad is drawn under the clip in force: whole, cut by the scissor, or not at all. *)
datatype QuadShow =
    | QuadShown
    | QuadCut
    | QuadOutside

fn quad_hidden(show: QuadShow): bool =
    case+ show of
    | QuadShown() => false
    | QuadCut() => false
    | QuadOutside() => true

(* Told once the vertices of a shown quad are queued: a draw call on the way (a change of texture, a
   full batch) leaves a loose batch, and what is queued after it may still be cut. *)
fn quad_queued(r: !Rend, show: QuadShow): void =
    case+ show of
    | QuadShown() => ()
    | QuadOutside() => ()
    | QuadCut() => let
            val+ @REND(s) = r
            val () = s.hold := BatchCut()
        in
            fold@(r)
        end

(* Both ends of a side on the same outer side of the clip along one axis (a negative extent swaps
   the ends). *)
fn axis_outside(a: float, b: float, low: float, high: float): bool =
    (a <= low andalso b <= low) orelse (a >= high andalso b >= high)

fn quad_inside(room: QuadRoom, x0: float, y0: float, x1: float, y1: float): bool =
    x0 >= room.left
        andalso x1 >= x0
        andalso x1 <= room.right
        andalso y0 >= room.top
        andalso y1 >= y0
        andalso y1 <= room.bottom

(* A quad that is not inside the shared room: outside the clip it is dropped, else the scissor must
   be the clip in force. *)
fn quad_admit_edge(r: !Rend, x0: float, y0: float, x1: float, y1: float): QuadShow = let
    val+ @REND(s) = r
    val clip = s.clip
    val scissor = s.scissor
    val () = fold@(r)
    val edges = quad_room(clip)
in
    if clip.width = 0 orelse clip.height = 0 then
        QuadOutside()
    else if axis_outside(x0, x1, edges.left, edges.right) then
        QuadOutside()
    else if axis_outside(y0, y1, edges.top, edges.bottom) then
        QuadOutside()
    else let
        val () =
            if clip_is(scissor, clip) then
                ()
            else
                scissor_move(r, clip, edges)
    in
        if quad_inside(edges, x0, y0, x1, y1) then
            QuadShown()
        else
            QuadCut()
    end
end

(* Asked before a quad enters the batch or is drawn alone: afterwards the scissor set in GL cuts
   the quad exactly as the clip in force does. A pixel is covered when its centre is, half a pixel
   from the clip's whole edges, so a quad whose edges (whole or not) stay inside the clip covers no
   pixel the scissor would cut, and one beside it covers none the scissor would leave. *)
fn quad_admit(r: !Rend, x0: float, y0: float, x1: float, y1: float): QuadShow = let
    val+ @REND(s) = r
    val inside = quad_inside(s.room, x0, y0, x1, y1)
    val () = fold@(r)
in
    if inside then
        QuadShown()
    else
        quad_admit_edge(r, x0, y0, x1, y1)
end

(* A quad of one colour whose edges are whole pixels, cut to the clip here: the clip's edges are
   whole too, so it covers the same pixels as under the scissor, which need not move for it. *)
fn quad_trim(r: !Rend, q: QuadRoom): QuadRoom = let
    val+ @REND(s) = r
    val inside = quad_inside(s.room, q.left, q.top, q.right, q.bottom)
    val clip = s.clip
    val () = fold@(r)
in
    if inside then
        q
    else if q.left > q.right orelse q.top > q.bottom then
        q
    else let
        val edges = quad_room(clip)
    in
        @{
            left = max(q.left, edges.left),
            top = max(q.top, edges.top),
            right = min(q.right, edges.right),
            bottom = min(q.bottom, edges.bottom)
        }
    end
end

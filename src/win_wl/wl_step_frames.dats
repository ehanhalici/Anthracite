(* The frames of a Wayland client: the buffers the window is shown from, the cursor, and what the compositor
   says of the graphics card (win_wl/wl_client.sats, win_wl/wl_steps.sats). *)
#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "foundation/pixel.sats"
staload "mem.sats"
staload "win/input.sats"
staload "win_wl/wl_client.sats"
staload "win_wl/wl_frames.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_requests.sats"
staload "win_wl/wl_scale.sats"
staload "win_wl/wl_steps.sats"
staload "win_wl/wl_surface.sats"
staload "win_wl/wl_wire.sats"
#include "foundation/quotient.hats"

(* The words of a frame: the configure, the size, the scale, the buffer, its parts and the end. *)
stadef FRAME_WORDS = 113

macdef FRAME_WORDS = 113

(* ---- The places ---- *)

fn frame_at{i:nat | i < FRAME_PLACES}(frames: !Frames, i: int(i)):<> FrameRow = frames[i]

fn frame_put{i:nat | i < FRAME_PLACES}(frames: !Frames, i: int(i), row: FrameRow):<!wrt> void =
    frames[i] := row

(* The compositor has read the buffer of that number. *)
fun frame_released{i:nat | i <= FRAME_PLACES} .<FRAME_PLACES-i>. (
    frames: !Frames,
    id: Word,
    i: int(i)
):<!wrt> void =
    if i >= FRAME_PLACES then
        ()
    else let
        val row = frame_at(frames, i)
    in
        if object_has(row.buffer, id) then
            frame_put(frames, i, @{buffer = row.buffer, size = row.size, shown = false})
        else
            frame_released(frames, id, i + 1)
    end

implement frame_returned(r) =
    case+ r.frame_wait of
    | WaitsForReturn() => let
            val () = r.frame_wait := WaitsNot()
        in
            r.expose_due := true
        end
    | WaitsForRoom() => ()
    (* the number of an object is no memory *)
    | WaitsForMemory() => ()
    | WaitsNot() => ()

(* A buffer has memory: a frame that waits for some can be drawn into it. *)
fn buffer_returned(r: &Client >> _):<!wrt> void =
    case+ r.frame_wait of
    | WaitsForMemory() => let
            val () = r.frame_wait := WaitsNot()
            val () = r.retry.due := 0LL
        in
            r.expose_due := true
        end
    | WaitsForReturn() => frame_returned(r)
    | WaitsForRoom() => ()
    | WaitsNot() => ()

implement step_buffer(r, message, n, m) =
    if message.event = EV_wl_buffer_release then let
        val () = frame_released(r.frames, message.object, 0)
        val () = buffer_returned(r)
    in
        stepped(n, m)
    end else
        stepped(n, m)

implement row_state(r, place) = let
    val row = frame_at(r.frames, place)
in
    if ~object_is(row.buffer) then
        PlaceEmpty()
    else if row.shown then
        PlaceShown()
    else
        PlaceFree()
end

(* How many buffers the compositor reads: the n before number i, and those from it on. *)
fun frames_shown{i,n:nat | n <= i; i <= FRAME_PLACES} .<FRAME_PLACES-i>. (
    frames: !Frames,
    i: int(i),
    n: int(n)
):<> natLte(FRAME_PLACES) =
    if i >= FRAME_PLACES then
        n
    else let
        val row = frame_at(frames, i)
    in
        if row.shown then
            frames_shown(frames, i + 1, n + 1)
        else
            frames_shown(frames, i + 1, n)
    end

(* Which places are open does not tell: a surface need not use all of them, and memory can be refused. Of two
   buffers or more that are read one comes back by itself; the one on the screen may stay there until it has
   another in its place, and that is the frame there is no memory for. *)
implement row_later(r) =
    if r.written + FRAME_WORDS > OUTPUT_WORDS then
        r.frame_wait := WaitsForRoom()
    else if frames_shown(r.frames, 0, 0) >= 2 then
        r.frame_wait := WaitsForReturn()
    else
        r.frame_wait := WaitsForMemory()

implement row_is_retried(r) = r.retry.pause > 0

(* ---- Buffers ---- *)

implement pool_make(r, bytes) = let
    val m = r.written
    val shm = r.ids.shm
in
    if client_is_lost(r) then
        object_none(IF_wl_shm_pool())
    else if m + STEP_WORDS > OUTPUT_WORDS then
        object_none(IF_wl_shm_pool())
    else if object_is(shm) then let
        val pool = object_new(r.table, IF_wl_shm_pool())
    in
        if object_is(pool) then let
            val () = r.written := wl_shm_create_pool(r.output, m, shm, pool, word_of(bytes))
        in
            pool
        end else
            pool
    end else
        object_none(IF_wl_shm_pool())
end

(* A word of farewell has the room that is kept free of all else. *)
implement pool_drop(r, pool) = let
    val m = r.written
    val () = object_gone(r.table, pool)
in
    if client_is_lost(r) then
        ()
    else if m + 2 > OUTPUT_WORDS then
        ()
    else if object_is(pool) then
        r.written := wl_shm_pool_destroy(r.output, m, pool)
    else
        ()
end

(* The buffer stands at the place, and the one before is no more. *)
fn frame_stands{m:nat | m + 2 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    place: FramePlace,
    buffer: ObjectOr0(K_wl_buffer),
    size: Size
):<!wrt> void = let
    val row = frame_at(r.frames, place)
    val before = row.buffer
    val () = frame_put(r.frames, place, @{buffer = buffer, size = size, shown = false})
    val () = object_gone(r.table, before)
in
    if object_is(before) then
        r.written := wl_buffer_destroy(r.output, m, before)
    else
        r.written := m
end

(* Whether something can stand at the place now. *)
fn frame_open(r: &Client, place: FramePlace):<> bool = let
    val row = frame_at(r.frames, place)
in
    if client_is_lost(r) then false else ~row.shown
end

implement row_from_pool(r, place, pool, span) = let
    val m = r.written
in
    if ~frame_open(r, place) then
        false
    else if m + STEP_WORDS > OUTPUT_WORDS then
        false
    else if object_is(pool) then let
        val buffer = object_new(r.table, IF_wl_buffer())
    in
        if object_is(buffer) then let
            val m2 = wl_shm_pool_create_buffer(
                r.output,
                m,
                pool,
                buffer,
                word_of(span.at),
                word_of(span.size.w),
                word_of(span.size.h),
                word_of(span.stride),
                word_of(EN_wl_shm_format_xrgb8888)
            )
            val () = frame_stands(r, m2, place, buffer, span.size)
        in
            true
        end else
            false
    end else
        false
end

implement row_from_card(r, place, span) = let
    val m = r.written
    val dmabuf = r.ids.dmabuf
in
    if ~frame_open(r, place) then
        false
    else if m + STEP_WORDS > OUTPUT_WORDS then
        false
    else if ~object_room(r.table, 2) then
        false
    else if object_is(dmabuf) then let
        val params = object_new(r.table, IF_zwp_linux_buffer_params_v1())
        val buffer = object_new(r.table, IF_wl_buffer())
    in
        if ~object_is(params) then
            false
        else if object_is(buffer) then let
            val m = zwp_linux_dmabuf_v1_create_params(r.output, m, dmabuf, params)
            val m = zwp_linux_buffer_params_v1_add(
                r.output,
                m,
                params,
                word_of(0),
                word_of(span.at),
                word_of(span.stride),
                span.modifier.high,
                span.modifier.low
            )
            val m = zwp_linux_buffer_params_v1_create_immed(
                r.output,
                m,
                params,
                buffer,
                word_of(span.size.w),
                word_of(span.size.h),
                span.format,
                word_of(0)
            )
            val m = zwp_linux_buffer_params_v1_destroy(r.output, m, params)
            val () = object_gone(r.table, params)
            val () = frame_stands(r, m, place, buffer, span.size)
        in
            true
        end else
            false
    end else
        false
end

implement row_clear(r, place) = let
    val m = r.written
    val row = frame_at(r.frames, place)
    val buffer = row.buffer
    val () = frame_put(
        r.frames,
        place,
        @{buffer = object_none(IF_wl_buffer()), size = @{w = 0, h = 0}, shown = false}
    )
    val () = object_gone(r.table, buffer)
in
    if client_is_lost(r) then
        ()
    else if m + 2 > OUTPUT_WORDS then
        ()
    else if object_is(buffer) then
        r.written := wl_buffer_destroy(r.output, m, buffer)
    else
        ()
end

implement step_buffer_params(r, message, n, m) =
    if message.event = EV_zwp_linux_buffer_params_v1_failed then let
        val () = client_lose(r, LostImport())
    in
        stepped_for(n, m, StepLost())
    end else
        stepped(n, m)

(* ---- A frame ---- *)

(* The scale of a buffer without a viewport, where it is whole. *)
fn whole_scale(scale: Scale):<> [k:pos | k <= 8] int(k) = let
    val k = quotient(scale, SCALE_ONE)
in
    if k < 1 then 1 else if k > 8 then 8 else k
end

(* The window has the shape of the frame from this frame on. *)
fn shape_told{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface),
    shape: Geometry
):<!wrt> Written(m, 4) = let
    val viewport = r.ids.viewport
    val k = whole_scale(shape.scale)
in
    if object_is(viewport) then
        wp_viewport_set_destination(r.output, m, viewport, word_of(shape.w), word_of(shape.h))
    else if k = r.window.buffer_scale then
        m
    else let
        val () = r.window.buffer_scale := k
    in
        wl_surface_set_buffer_scale(r.output, m, surface, word_of(k))
    end
end

implement shape_taken{m}(r, m, surface) = let
    val xdg_surface = r.ids.xdg_surface
    val next = r.window.next
    val m2 = (
        if ~r.window.pending then
            m
        else if object_is(xdg_surface) then let
            val () = r.window.pending := false
        in
            xdg_surface_ack_configure(r.output, m, xdg_surface, r.window.serial)
        end else
            m
    ): Written(m, 3)
    val () = r.window.shown := next
    val () = r.window.acked := true
in
    shape_told(r, m2, surface, next)
end

(* The parts from number i on, those that are not empty. *)
fun parts_told
    {i,n:nat | i <= n; n <= FRAME_PARTS}
    {m:nat | m + 6 * (n - i) <= OUTPUT_WORDS}
    .<n-i>.
(
    out: !OutputBytes,
    m: int(m),
    surface: Object(K_wl_surface),
    parts: &(@[FramePart][FRAME_PARTS]),
    i: int(i),
    n: int(n)
):<!wrt> Written(m, 6 * (n - i)) =
    if i >= n then
        m
    else let
        val part = parts.[i]
    in
        if part.w = 0 orelse part.h = 0 then
            parts_told(out, m, surface, parts, i + 1, n)
        else let
            val m2 = wl_surface_damage_buffer(
                out,
                m,
                surface,
                word_of(part.x),
                word_of(part.y),
                word_of(part.w),
                word_of(part.h)
            )
        in
            parts_told(out, m2, surface, parts, i + 1, n)
        end
    end

fn frame_sent{m:nat | m + FRAME_WORDS - 7 <= OUTPUT_WORDS}{n:nat | n <= FRAME_PARTS}(
    r: &Client >> _,
    m: int(m),
    place: FramePlace,
    surface: Object(K_wl_surface),
    parts: &(@[FramePart][FRAME_PARTS]),
    n: int(n)
):<!wrt> void = let
    val row = frame_at(r.frames, place)
    val m2 = wl_surface_attach(r.output, m, surface, row.buffer, word_of(0), word_of(0))
    val m3 = parts_told(r.output, m2, surface, parts, 0, n)
    val () = r.written := wl_surface_commit(r.output, m3, surface)
in
    frame_put(r.frames, place, @{buffer = row.buffer, size = row.size, shown = true})
end

(* A frame is shown: the next one that is refused is the first again. *)
fn retry_over(r: &Client >> _):<!wrt> void = let
    val () = r.retry := @{pause = 0, due = 0LL}
in
    case+ r.frame_wait of
    | WaitsForMemory() => r.frame_wait := WaitsNot()
    | WaitsForRoom() => ()
    | WaitsForReturn() => ()
    | WaitsNot() => ()
end

fn is_size(a: Size, b: Size):<> bool = a.w = b.w andalso a.h = b.h

fn frame_not_now(r: &Client >> _):<!wrt> FrameFate = let
    val () = row_later(r)
in
    FrameNotNow()
end

implement row_show(r, place, parts, n) = let
    val m = r.written
    val row = frame_at(r.frames, place)
    val surface = r.ids.surface
in
    if client_is_lost(r) then
        FrameNotNow()
    else if m + FRAME_WORDS > OUTPUT_WORDS then
        frame_not_now(r)
    else if row.shown orelse ~object_is(row.buffer) then
        frame_not_now(r)
    else if ~object_is(surface) then
        FrameNotNow()
    else if is_size(row.size, r.window.next.pixels) then let
        val m2 = shape_taken(r, m, surface)
        val () = frame_sent(r, m2, place, surface, parts, n)
        val () = retry_over(r)
    in
        FrameShown()
    end else if ~r.window.acked then let
        val () = r.expose_due := true
    in
        FrameOfThePast()
    end else if is_size(row.size, r.window.shown.pixels) then let
        val () = frame_sent(r, m, place, surface, parts, n)
        val () = retry_over(r)
    in
        FrameShown()
    end else let
        val () = r.expose_due := true
    in
        FrameOfThePast()
    end
end

(* ---- The cursor ---- *)

implement cursor_set(r, m) = let
    val pointer = r.ids.pointer
    val device = r.ids.shape_device
    val surface = r.ids.cursor_surface
    val serial = r.pointer.serial
in
    if ~r.pointer.inside then
        m
    else if object_is(device) then
        wp_cursor_shape_device_v1_set_shape(
            r.output,
            m,
            device,
            serial,
            word_of(EN_wp_cursor_shape_device_v1_shape_default)
        )
    else if ~object_is(pointer) then
        m
    else if ~object_is(surface) then
        m
    else
        (* its tip is its first pixel *)
        wl_pointer_set_cursor(r.output, m, pointer, serial, surface, word_of(0), word_of(0))
end

implement cursor_wanted(r) = let
    val scale = r.window.next.scale
in
    if object_is(r.ids.shape_manager) then
        0
    else if ~object_is(r.ids.pointer) then
        0
    else if scale = r.cursor_scale then
        0
    else
        scale
end

fn cursor_viewport_made{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface)
):<!wrt> Written(m, 4) = let
    val viewporter = r.ids.viewporter
in
    if ~object_is(r.ids.viewport) then
        m
    else if object_is(viewporter) then let
        val viewport = object_new(r.table, IF_wp_viewport())
    in
        if object_is(viewport) then let
            val () = r.ids.cursor_viewport := viewport
        in
            wp_viewporter_get_viewport(r.output, m, viewporter, viewport, surface)
        end else
            m
    end else
        m
end

(* The surface of the cursor, made with its first picture. *)
fn cursor_surface_made{m:nat | m + 7 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m)
):<!wrt> Written(m, 7) = let
    val compositor = r.ids.compositor
in
    if object_is(r.ids.cursor_surface) then
        m
    else if object_is(compositor) then let
        val surface = object_new(r.table, IF_wl_surface())
    in
        if object_is(surface) then let
            val () = r.ids.cursor_surface := surface
            val m2 = wl_compositor_create_surface(r.output, m, compositor, surface)
        in
            cursor_viewport_made(r, m2, surface)
        end else
            m
    end else
        m
end

(* The picture is CURSOR_SIDE logical pixels wide, whatever pixels it has. *)
fn cursor_shaped{m:nat | m + 4 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface),
    scale: Scale
):<!wrt> Written(m, 4) = let
    val viewport = r.ids.cursor_viewport
in
    if object_is(viewport) then
        wp_viewport_set_destination(
            r.output,
            m,
            viewport,
            word_of(CURSOR_SIDE),
            word_of(CURSOR_SIDE)
        )
    else
        wl_surface_set_buffer_scale(r.output, m, surface, word_of(whole_scale(scale)))
end

fn cursor_shown{m:nat | m + 33 <= OUTPUT_WORDS}(
    r: &Client >> _,
    m: int(m),
    surface: Object(K_wl_surface),
    buffer: Object(K_wl_buffer),
    side: CursorPixels,
    scale: Scale
):<!wrt> void = let
    val before = r.ids.cursor_buffer
    val () = r.ids.cursor_buffer := buffer
    val () = object_gone(r.table, before)
    val m = wl_surface_attach(r.output, m, surface, buffer, word_of(0), word_of(0))
    val m = wl_surface_damage_buffer(
        r.output,
        m,
        surface,
        word_of(0),
        word_of(0),
        word_of(side),
        word_of(side)
    )
    val m = cursor_shaped(r, m, surface, scale)
    val m = wl_surface_commit(r.output, m, surface)
    val m = (
        if object_is(before) then
            wl_buffer_destroy(r.output, m, before)
        else
            m
    ): Written(m, 19)
in
    r.written := cursor_set(r, m)
end

implement cursor_begun(r, scale) = r.cursor_scale := scale

implement cursor_from_pool(r, pool, side, scale) = let
    val m = r.written
in
    if client_is_lost(r) then
        ()
    else if m + STEP_WORDS > OUTPUT_WORDS then
        ()
    else if object_is(pool) then let
        val m2 = cursor_surface_made(r, m)
        val () = r.written := m2
        val surface = r.ids.cursor_surface
        val buffer = object_new(r.table, IF_wl_buffer())
    in
        if ~object_is(buffer) then
            ()
        else if object_is(surface) then let
            val m3 = wl_shm_pool_create_buffer(
                r.output,
                m2,
                pool,
                buffer,
                word_of(0),
                word_of(side),
                word_of(side),
                word_of(4 * side),
                word_of(EN_wl_shm_format_argb8888)
            )
        in
            cursor_shown(r, m3, surface, buffer, side, scale)
        end else
            object_gone(r.table, buffer)
    end else
        ()
end

(* ---- What waits for room ---- *)

fn told_when_room(r: &Client >> _, which: SelectionName):<!wrt> void = let
    val m = r.written
in
    if m + STEP_WORDS <= OUTPUT_WORDS then let
        val m2 = selection_told(r, which, m)
    in
        r.written := m2
    end else
        ()
end

implement client_settle(r) =
    if client_is_lost(r) then
        ()
    else let
        val () = told_when_room(r, OfClipboard())
        val () = told_when_room(r, OfPrimary())
    in
        case+ r.frame_wait of
        | WaitsForRoom() =>
            if r.written + FRAME_WORDS > OUTPUT_WORDS then
                ()
            else let
                val () = r.frame_wait := WaitsNot()
            in
                r.expose_due := true
            end
        | WaitsForReturn() => ()
        | WaitsForMemory() => ()
        | WaitsNot() => ()
    end

(* ---- The graphics card ---- *)

implement card_ask(r, format) = let
    val m = r.written
    val registry = r.ids.registry
in
    if client_is_lost(r) then
        false
    else if r.card.version < LOW_zwp_linux_dmabuf_v1 then
        false
    else if m + STEP_WORDS > OUTPUT_WORDS then
        false
    else if ~object_room(r.table, 2) then
        false
    else if object_is(registry) then let
        val dmabuf = object_new(r.table, IF_zwp_linux_dmabuf_v1())
        val feedback = object_new(r.table, IF_zwp_linux_dmabuf_feedback_v1())
    in
        if ~object_is(dmabuf) then
            false
        else if object_is(feedback) then let
            val () = r.ids.dmabuf := dmabuf
            val () = r.ids.feedback := feedback
            val () = r.card.format := format
            val () = r.card.told := false
            val () = r.card.modifiers := 0
            val m2 = wl_registry_bind(
                r.output,
                m,
                registry,
                r.card.name,
                "zwp_linux_dmabuf_v1",
                word_of(TOP_zwp_linux_dmabuf_v1),
                dmabuf
            )
            val () =
                r.written :=
                    zwp_linux_dmabuf_v1_get_default_feedback(r.output, m2, dmabuf, feedback)
        in
            true
        end else
            false
    end else
        false
end

implement card_formats(r, formats) = let
    val before = r.formats
    val () = r.formats := formats
in
    case+ before of
    | ~FormatsNone() => ()
    | ~FormatsAt(bytes, _) => bufn_free(bytes)
end

implement card_told(r) = r.card.told

fn modifier_at{i:nat | i < MODIFIERS}(modifiers: !Modifiers, i: int(i)):<> Modifier = modifiers[i]

implement card_modifier_at(r, i) = modifier_at(r.modifiers, i)

fn same_modifier(a: Modifier, b: Modifier):<> bool =
    word_same(a.high, b.high) andalso word_same(a.low, b.low)

fun modifier_known{i,n:nat | i <= n; n <= MODIFIERS} .<n-i>. (
    modifiers: !Modifiers,
    i: int(i),
    n: int(n),
    modifier: Modifier
):<> bool =
    if i >= n then
        false
    else if same_modifier(modifier_at(modifiers, i), modifier) then
        true
    else
        modifier_known(modifiers, i + 1, n, modifier)

(* One more, when it is new and there is room: the first are those the compositor likes best. *)
fn modifier_added(
    modifiers: !Modifiers,
    n: natLte(MODIFIERS),
    modifier: Modifier
):<!wrt> natLte(MODIFIERS) =
    if modifier_known(modifiers, 0, n, modifier) then
        n
    else if n < MODIFIERS then let
        val () = modifiers[n] := modifier
    in
        n + 1
    end else
        n

(* Row i of the table, when it is of the format; the low word of a modifier comes first, as on every machine
   with a small byte first. *)
fn row_added{c,n:nat | n <= c; c <= FORMAT_TABLE_BYTES}{i:nat | i < 65536}(
    table: !BufN(c),
    n: int(n),
    i: int(i),
    format: Word,
    modifiers: !Modifiers,
    count: natLte(MODIFIERS)
):<!wrt> natLte(MODIFIERS) =
    if 16 * i + 16 > n then
        count
    else if word_same(word_at(table, 4 * i), format) then
        modifier_added(
            modifiers,
            count,
            @{high = word_at(table, 4 * i + 3), low = word_at(table, 4 * i + 2)}
        )
    else
        count

(* The rows numbered by the k halves of words from byte b of the input on. *)
fun rows_added
    {c,n:nat | n <= c; c <= FORMAT_TABLE_BYTES}
    {b,k:nat | b + 2 * k <= INPUT_BYTES}
    .<k>.
(
    table: !BufN(c),
    n: int(n),
    input: !InputBytes,
    b: int(b),
    k: int(k),
    format: Word,
    modifiers: !Modifiers,
    count: natLte(MODIFIERS)
):<!wrt> natLte(MODIFIERS) =
    if k = 0 then
        count
    else let
        val i = bufn_get(input, b) + 256 * bufn_get(input, b + 1)
        val more = row_added(table, n, i, format, modifiers, count)
    in
        rows_added(table, n, input, b + 2, k - 1, format, modifiers, more)
    end

(* The rows named by the bytes, two each. *)
fn formats_added{b,k:nat | b + k <= INPUT_BYTES}(
    r: &Client >> _,
    b: int(b),
    bytes: int(k)
):<!wrt> void = let
    prval () = quotient_le{k,2}()
    prval () = quotient_mul_le{k}{2}()
    val rows = arith_ndiv(bytes, 2)
    val format = r.card.format
    val count = r.card.modifiers
    val more = (
        case+ r.formats of
        | FormatsNone() => count
        | FormatsAt(table, n) => rows_added(table, n, r.input, b, rows, format, r.modifiers, count)
    ): natLte(MODIFIERS)
in
    r.card.modifiers := more
end

(* A device is eight bytes. *)
fn device_in{s,z:nat | 4 * s + 4 * z <= INPUT_BYTES}{k:nat | k < z}(
    r: &Client,
    message: MessageAt(s, z),
    k: int(k)
):<> Modifier =
    if k + 2 < message.words then
        @{high = word_in(r, message, k + 2), low = word_in(r, message, k + 1)}
    else
        @{high = word_of(0), low = word_of(0)}

implement step_feedback(r, message, n, m) =
    if message.event = EV_zwp_linux_dmabuf_feedback_v1_format_table then (
        if message.words >= LEN_zwp_linux_dmabuf_feedback_v1_format_table then let
            val size = word_in(r, message, AT_zwp_linux_dmabuf_feedback_v1_format_table_size)
            val () = r.file_bytes := word_count(size)
            val () = r.card.told := false
            val () = r.card.modifiers := 0
        in
            stepped_for(n, m, StepFormats())
        end else
            malformed(r, n, m)
    ) else if message.event = EV_zwp_linux_dmabuf_feedback_v1_main_device then (
        if message.words >= LEN_zwp_linux_dmabuf_feedback_v1_main_device then let
            val device = device_in(r, message, AT_zwp_linux_dmabuf_feedback_v1_main_device_device)
            val () = r.card.device := device
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_zwp_linux_dmabuf_feedback_v1_tranche_target_device then (
        if message.words >= LEN_zwp_linux_dmabuf_feedback_v1_tranche_target_device then let
            val device =
                device_in(r, message, AT_zwp_linux_dmabuf_feedback_v1_tranche_target_device_device)
            val () = r.card.for_device := same_modifier(device, r.card.device)
        in
            stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_zwp_linux_dmabuf_feedback_v1_tranche_formats then (
        if message.words >= LEN_zwp_linux_dmabuf_feedback_v1_tranche_formats then let
            val @(b, bytes) =
                bytes_in(r, message, AT_zwp_linux_dmabuf_feedback_v1_tranche_formats_indices)
        in
            if bytes < 0 then
                malformed(r, n, m)
            else if r.card.for_device then let
                val () = formats_added(r, b, bytes)
            in
                stepped(n, m)
            end else
                stepped(n, m)
        end else
            malformed(r, n, m)
    ) else if message.event = EV_zwp_linux_dmabuf_feedback_v1_done then let
        val () = r.card.told := true
    in
        stepped(n, m)
    end else
        stepped(n, m)

(* The requests the program makes, one function each: it writes the message at word m of what goes out and
   answers the word after it, so a message that might not fit does not type-check. The names are the
   protocol's, <interface>_<request>, and the parameters its arguments, by name, kind and order
   (tests/win_wl/check_protocol.py holds them against its description). A descriptor is no part of the bytes:
   the comment (+ fd) marks the requests one goes with. Pure. *)
staload "foundation/arith.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_wire.sats"
staload "win_wl/wl_objects.sats"

fun wl_display_sync{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_display),
    callback: Object(K_wl_callback)
):<!wrt> int(m + 3)
fun wl_display_get_registry{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_display),
    registry: Object(K_wl_registry)
):<!wrt> int(m + 3)
fun wl_registry_bind{m:nat | m + 18 <= OUTPUT_WORDS}{k:int}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_registry),
    name: Word,
    interface: ShortText,
    version: Word,
    id: Object(k)
):<!wrt> [r:nat | m < r; r <= m + 18] int(r)
fun wl_compositor_create_surface{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_compositor),
    id: Object(K_wl_surface)
):<!wrt> int(m + 3)
(* + fd *)
fun wl_shm_create_pool{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_shm),
    id: Object(K_wl_shm_pool),
    size: Word
):<!wrt> int(m + 4)
fun wl_shm_pool_create_buffer{m:nat | m + 8 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_shm_pool),
    id: Object(K_wl_buffer),
    offset: Word,
    width: Word,
    height: Word,
    stride: Word,
    format: Word
):<!wrt> int(m + 8)
fun wl_shm_pool_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_shm_pool)
):<!wrt> int(m + 2)
fun wl_buffer_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_buffer)
):<!wrt> int(m + 2)
fun wl_surface_attach{m:nat | m + 5 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_surface),
    buffer: ObjectOr0(K_wl_buffer),
    x: Word,
    y: Word
):<!wrt> int(m + 5)
fun wl_surface_commit{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_surface)
):<!wrt> int(m + 2)
fun wl_surface_set_buffer_scale{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_surface),
    scale: Word
):<!wrt> int(m + 3)
fun wl_surface_damage_buffer{m:nat | m + 6 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_surface),
    x: Word,
    y: Word,
    width: Word,
    height: Word
):<!wrt> int(m + 6)
fun wl_seat_get_pointer{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_seat),
    id: Object(K_wl_pointer)
):<!wrt> int(m + 3)
fun wl_seat_get_keyboard{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_seat),
    id: Object(K_wl_keyboard)
):<!wrt> int(m + 3)
fun wl_seat_release{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_seat)
):<!wrt> int(m + 2)
fun wl_pointer_set_cursor{m:nat | m + 6 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_pointer),
    serial: Word,
    surface: ObjectOr0(K_wl_surface),
    hotspot_x: Word,
    hotspot_y: Word
):<!wrt> int(m + 6)
fun wl_pointer_release{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_pointer)
):<!wrt> int(m + 2)
fun wl_keyboard_release{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_keyboard)
):<!wrt> int(m + 2)
fun wl_output_release{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_output)
):<!wrt> int(m + 2)
fun wl_data_device_manager_create_data_source{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_device_manager),
    id: Object(K_wl_data_source)
):<!wrt> int(m + 3)
fun wl_data_device_manager_get_data_device{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_device_manager),
    id: Object(K_wl_data_device),
    seat: Object(K_wl_seat)
):<!wrt> int(m + 4)
fun wl_data_device_set_selection{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_device),
    source: ObjectOr0(K_wl_data_source),
    serial: Word
):<!wrt> int(m + 4)
fun wl_data_device_release{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_device)
):<!wrt> int(m + 2)
(* + fd *)
fun wl_data_offer_receive{m:nat | m + 15 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_offer),
    mime_type: ShortText
):<!wrt> [r:nat | m < r; r <= m + 15] int(r)
fun wl_data_offer_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_offer)
):<!wrt> int(m + 2)
fun wl_data_source_offer{m:nat | m + 15 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_source),
    mime_type: ShortText
):<!wrt> [r:nat | m < r; r <= m + 15] int(r)
fun wl_data_source_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wl_data_source)
):<!wrt> int(m + 2)
fun xdg_wm_base_get_xdg_surface{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_wm_base),
    id: Object(K_xdg_surface),
    surface: Object(K_wl_surface)
):<!wrt> int(m + 4)
fun xdg_wm_base_pong{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_wm_base),
    serial: Word
):<!wrt> int(m + 3)
fun xdg_surface_get_toplevel{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_surface),
    id: Object(K_xdg_toplevel)
):<!wrt> int(m + 3)
fun xdg_surface_ack_configure{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_surface),
    serial: Word
):<!wrt> int(m + 3)
fun xdg_toplevel_set_title{m:nat | m + 15 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_toplevel),
    title: ShortText
):<!wrt> [r:nat | m < r; r <= m + 15] int(r)
fun xdg_toplevel_set_app_id{m:nat | m + 15 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_toplevel),
    app_id: ShortText
):<!wrt> [r:nat | m < r; r <= m + 15] int(r)
fun xdg_toplevel_set_min_size{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_xdg_toplevel),
    width: Word,
    height: Word
):<!wrt> int(m + 4)
fun zxdg_decoration_manager_v1_get_toplevel_decoration{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zxdg_decoration_manager_v1),
    id: Object(K_zxdg_toplevel_decoration_v1),
    toplevel: Object(K_xdg_toplevel)
):<!wrt> int(m + 4)
fun zxdg_toplevel_decoration_v1_set_mode{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zxdg_toplevel_decoration_v1),
    mode: Word
):<!wrt> int(m + 3)
fun wp_viewporter_get_viewport{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wp_viewporter),
    id: Object(K_wp_viewport),
    surface: Object(K_wl_surface)
):<!wrt> int(m + 4)
fun wp_viewport_set_destination{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wp_viewport),
    width: Word,
    height: Word
):<!wrt> int(m + 4)
fun wp_fractional_scale_manager_v1_get_fractional_scale{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wp_fractional_scale_manager_v1),
    id: Object(K_wp_fractional_scale_v1),
    surface: Object(K_wl_surface)
):<!wrt> int(m + 4)
fun zwp_primary_selection_device_manager_v1_create_source{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_device_manager_v1),
    id: Object(K_zwp_primary_selection_source_v1)
):<!wrt> int(m + 3)
fun zwp_primary_selection_device_manager_v1_get_device{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_device_manager_v1),
    id: Object(K_zwp_primary_selection_device_v1),
    seat: Object(K_wl_seat)
):<!wrt> int(m + 4)
fun zwp_primary_selection_device_v1_set_selection{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_device_v1),
    source: ObjectOr0(K_zwp_primary_selection_source_v1),
    serial: Word
):<!wrt> int(m + 4)
fun zwp_primary_selection_device_v1_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_device_v1)
):<!wrt> int(m + 2)
(* + fd *)
fun zwp_primary_selection_offer_v1_receive{m:nat | m + 15 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_offer_v1),
    mime_type: ShortText
):<!wrt> [r:nat | m < r; r <= m + 15] int(r)
fun zwp_primary_selection_offer_v1_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_offer_v1)
):<!wrt> int(m + 2)
fun zwp_primary_selection_source_v1_offer{m:nat | m + 15 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_source_v1),
    mime_type: ShortText
):<!wrt> [r:nat | m < r; r <= m + 15] int(r)
fun zwp_primary_selection_source_v1_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_primary_selection_source_v1)
):<!wrt> int(m + 2)
fun wp_cursor_shape_manager_v1_get_pointer{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wp_cursor_shape_manager_v1),
    cursor_shape_device: Object(K_wp_cursor_shape_device_v1),
    pointer: Object(K_wl_pointer)
):<!wrt> int(m + 4)
fun wp_cursor_shape_device_v1_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wp_cursor_shape_device_v1)
):<!wrt> int(m + 2)
fun wp_cursor_shape_device_v1_set_shape{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_wp_cursor_shape_device_v1),
    serial: Word,
    shape: Word
):<!wrt> int(m + 4)
fun zwp_linux_dmabuf_v1_create_params{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_linux_dmabuf_v1),
    params_id: Object(K_zwp_linux_buffer_params_v1)
):<!wrt> int(m + 3)
fun zwp_linux_dmabuf_v1_get_default_feedback{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_linux_dmabuf_v1),
    id: Object(K_zwp_linux_dmabuf_feedback_v1)
):<!wrt> int(m + 3)
fun zwp_linux_buffer_params_v1_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_linux_buffer_params_v1)
):<!wrt> int(m + 2)
(* + fd *)
fun zwp_linux_buffer_params_v1_add{m:nat | m + 7 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_linux_buffer_params_v1),
    plane_idx: Word,
    offset: Word,
    stride: Word,
    modifier_hi: Word,
    modifier_lo: Word
):<!wrt> int(m + 7)
fun zwp_linux_buffer_params_v1_create_immed{m:nat | m + 7 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_linux_buffer_params_v1),
    buffer_id: Object(K_wl_buffer),
    width: Word,
    height: Word,
    format: Word,
    flags: Word
):<!wrt> int(m + 7)
fun zwp_linux_dmabuf_feedback_v1_destroy{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Object(K_zwp_linux_dmabuf_feedback_v1)
):<!wrt> int(m + 2)

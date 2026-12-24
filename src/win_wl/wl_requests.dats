#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "win_wl/wl_proto.sats"
staload "win_wl/wl_wire.sats"
staload "win_wl/wl_objects.sats"
staload "win_wl/wl_requests.sats"

(* A message of n words more than its head. *)

fn message0{m:nat | m + 2 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16)
):<!wrt> int(m + 2) = let
    val () = put_head(out, m, self, number, 2)
in
    m + 2
end

fn message1{m:nat | m + 3 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16),
    a0: Word
):<!wrt> int(m + 3) = let
    val () = put_head(out, m, self, number, 3)
    val () = put_word(out, m + 2, a0)
in
    m + 3
end

fn message2{m:nat | m + 4 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16),
    a0: Word,
    a1: Word
):<!wrt> int(m + 4) = let
    val () = put_head(out, m, self, number, 4)
    val () = put_word(out, m + 2, a0)
    val () = put_word(out, m + 3, a1)
in
    m + 4
end

fn message3{m:nat | m + 5 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16),
    a0: Word,
    a1: Word,
    a2: Word
):<!wrt> int(m + 5) = let
    val () = put_head(out, m, self, number, 5)
    val () = put_word(out, m + 2, a0)
    val () = put_word(out, m + 3, a1)
    val () = put_word(out, m + 4, a2)
in
    m + 5
end

fn message4{m:nat | m + 6 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16),
    a0: Word,
    a1: Word,
    a2: Word,
    a3: Word
):<!wrt> int(m + 6) = let
    val () = put_head(out, m, self, number, 6)
    val () = put_word(out, m + 2, a0)
    val () = put_word(out, m + 3, a1)
    val () = put_word(out, m + 4, a2)
    val () = put_word(out, m + 5, a3)
in
    m + 6
end

fn message5{m:nat | m + 7 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16),
    a0: Word,
    a1: Word,
    a2: Word,
    a3: Word,
    a4: Word
):<!wrt> int(m + 7) = let
    val () = put_head(out, m, self, number, 7)
    val () = put_word(out, m + 2, a0)
    val () = put_word(out, m + 3, a1)
    val () = put_word(out, m + 4, a2)
    val () = put_word(out, m + 5, a3)
    val () = put_word(out, m + 6, a4)
in
    m + 7
end

fn message6{m:nat | m + 8 <= OUTPUT_WORDS}(
    out: !OutputBytes,
    m: int(m),
    self: Word,
    number: natLt(16),
    a0: Word,
    a1: Word,
    a2: Word,
    a3: Word,
    a4: Word,
    a5: Word
):<!wrt> int(m + 8) = let
    val () = put_head(out, m, self, number, 8)
    val () = put_word(out, m + 2, a0)
    val () = put_word(out, m + 3, a1)
    val () = put_word(out, m + 4, a2)
    val () = put_word(out, m + 5, a3)
    val () = put_word(out, m + 6, a4)
    val () = put_word(out, m + 7, a5)
in
    m + 8
end

implement wl_display_sync(out, m, self, callback) =
    message1(out, m, object_word(self), OP_wl_display_sync, object_word(callback))

implement wl_display_get_registry(out, m, self, registry) =
    message1(out, m, object_word(self), OP_wl_display_get_registry, object_word(registry))

implement wl_registry_bind(out, m, self, name, interface, version, id) = let
    val () = put_word(out, m + 2, name)
    val r = put_text(out, m + 3, interface)
    val () = put_word(out, r, version)
    val () = put_word(out, r + 1, object_word(id))
    val () = put_head(out, m, object_word(self), OP_wl_registry_bind, r + 2 - m)
in
    r + 2
end

implement wl_compositor_create_surface(out, m, self, id) =
    message1(out, m, object_word(self), OP_wl_compositor_create_surface, object_word(id))

implement wl_shm_create_pool(out, m, self, id, size) =
    message2(out, m, object_word(self), OP_wl_shm_create_pool, object_word(id), size)

implement wl_shm_pool_create_buffer(out, m, self, id, offset, width, height, stride, format) =
    message6(
        out,
        m,
        object_word(self),
        OP_wl_shm_pool_create_buffer,
        object_word(id),
        offset,
        width,
        height,
        stride,
        format
    )

implement wl_shm_pool_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_wl_shm_pool_destroy)

implement wl_buffer_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_wl_buffer_destroy)

implement wl_surface_attach(out, m, self, buffer, x, y) =
    message3(out, m, object_word(self), OP_wl_surface_attach, object_word(buffer), x, y)

implement wl_surface_commit(out, m, self) =
    message0(out, m, object_word(self), OP_wl_surface_commit)

implement wl_surface_set_buffer_scale(out, m, self, scale) =
    message1(out, m, object_word(self), OP_wl_surface_set_buffer_scale, scale)

implement wl_surface_damage_buffer(out, m, self, x, y, width, height) =
    message4(out, m, object_word(self), OP_wl_surface_damage_buffer, x, y, width, height)

implement wl_seat_get_pointer(out, m, self, id) =
    message1(out, m, object_word(self), OP_wl_seat_get_pointer, object_word(id))

implement wl_seat_get_keyboard(out, m, self, id) =
    message1(out, m, object_word(self), OP_wl_seat_get_keyboard, object_word(id))

implement wl_seat_release(out, m, self) = message0(out, m, object_word(self), OP_wl_seat_release)

implement wl_pointer_set_cursor(out, m, self, serial, surface, hotspot_x, hotspot_y) =
    message4(
        out,
        m,
        object_word(self),
        OP_wl_pointer_set_cursor,
        serial,
        object_word(surface),
        hotspot_x,
        hotspot_y
    )

implement wl_pointer_release(out, m, self) =
    message0(out, m, object_word(self), OP_wl_pointer_release)

implement wl_keyboard_release(out, m, self) =
    message0(out, m, object_word(self), OP_wl_keyboard_release)

implement wl_output_release(out, m, self) =
    message0(out, m, object_word(self), OP_wl_output_release)

implement wl_data_device_manager_create_data_source(out, m, self, id) =
    message1(
        out,
        m,
        object_word(self),
        OP_wl_data_device_manager_create_data_source,
        object_word(id)
    )

implement wl_data_device_manager_get_data_device(out, m, self, id, seat) =
    message2(
        out,
        m,
        object_word(self),
        OP_wl_data_device_manager_get_data_device,
        object_word(id),
        object_word(seat)
    )

implement wl_data_device_set_selection(out, m, self, source, serial) =
    message2(
        out,
        m,
        object_word(self),
        OP_wl_data_device_set_selection,
        object_word(source),
        serial
    )

implement wl_data_device_release(out, m, self) =
    message0(out, m, object_word(self), OP_wl_data_device_release)

implement wl_data_offer_receive(out, m, self, mime_type) = let
    val r = put_text(out, m + 2, mime_type)
    val () = put_head(out, m, object_word(self), OP_wl_data_offer_receive, r - m)
in
    r
end

implement wl_data_offer_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_wl_data_offer_destroy)

implement wl_data_source_offer(out, m, self, mime_type) = let
    val r = put_text(out, m + 2, mime_type)
    val () = put_head(out, m, object_word(self), OP_wl_data_source_offer, r - m)
in
    r
end

implement wl_data_source_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_wl_data_source_destroy)

implement xdg_wm_base_get_xdg_surface(out, m, self, id, surface) =
    message2(
        out,
        m,
        object_word(self),
        OP_xdg_wm_base_get_xdg_surface,
        object_word(id),
        object_word(surface)
    )

implement xdg_wm_base_pong(out, m, self, serial) =
    message1(out, m, object_word(self), OP_xdg_wm_base_pong, serial)

implement xdg_surface_get_toplevel(out, m, self, id) =
    message1(out, m, object_word(self), OP_xdg_surface_get_toplevel, object_word(id))

implement xdg_surface_ack_configure(out, m, self, serial) =
    message1(out, m, object_word(self), OP_xdg_surface_ack_configure, serial)

implement xdg_toplevel_set_title(out, m, self, title) = let
    val r = put_text(out, m + 2, title)
    val () = put_head(out, m, object_word(self), OP_xdg_toplevel_set_title, r - m)
in
    r
end

implement xdg_toplevel_set_app_id(out, m, self, app_id) = let
    val r = put_text(out, m + 2, app_id)
    val () = put_head(out, m, object_word(self), OP_xdg_toplevel_set_app_id, r - m)
in
    r
end

implement xdg_toplevel_set_min_size(out, m, self, width, height) =
    message2(out, m, object_word(self), OP_xdg_toplevel_set_min_size, width, height)

implement zxdg_decoration_manager_v1_get_toplevel_decoration(out, m, self, id, toplevel) =
    message2(
        out,
        m,
        object_word(self),
        OP_zxdg_decoration_manager_v1_get_toplevel_decoration,
        object_word(id),
        object_word(toplevel)
    )

implement zxdg_toplevel_decoration_v1_set_mode(out, m, self, mode) =
    message1(out, m, object_word(self), OP_zxdg_toplevel_decoration_v1_set_mode, mode)

implement wp_viewporter_get_viewport(out, m, self, id, surface) =
    message2(
        out,
        m,
        object_word(self),
        OP_wp_viewporter_get_viewport,
        object_word(id),
        object_word(surface)
    )

implement wp_viewport_set_destination(out, m, self, width, height) =
    message2(out, m, object_word(self), OP_wp_viewport_set_destination, width, height)

implement wp_fractional_scale_manager_v1_get_fractional_scale(out, m, self, id, surface) =
    message2(
        out,
        m,
        object_word(self),
        OP_wp_fractional_scale_manager_v1_get_fractional_scale,
        object_word(id),
        object_word(surface)
    )

implement zwp_primary_selection_device_manager_v1_create_source(out, m, self, id) =
    message1(
        out,
        m,
        object_word(self),
        OP_zwp_primary_selection_device_manager_v1_create_source,
        object_word(id)
    )

implement zwp_primary_selection_device_manager_v1_get_device(out, m, self, id, seat) =
    message2(
        out,
        m,
        object_word(self),
        OP_zwp_primary_selection_device_manager_v1_get_device,
        object_word(id),
        object_word(seat)
    )

implement zwp_primary_selection_device_v1_set_selection(out, m, self, source, serial) =
    message2(
        out,
        m,
        object_word(self),
        OP_zwp_primary_selection_device_v1_set_selection,
        object_word(source),
        serial
    )

implement zwp_primary_selection_device_v1_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_zwp_primary_selection_device_v1_destroy)

implement zwp_primary_selection_offer_v1_receive(out, m, self, mime_type) = let
    val r = put_text(out, m + 2, mime_type)
    val () = put_head(out, m, object_word(self), OP_zwp_primary_selection_offer_v1_receive, r - m)
in
    r
end

implement zwp_primary_selection_offer_v1_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_zwp_primary_selection_offer_v1_destroy)

implement zwp_primary_selection_source_v1_offer(out, m, self, mime_type) = let
    val r = put_text(out, m + 2, mime_type)
    val () = put_head(out, m, object_word(self), OP_zwp_primary_selection_source_v1_offer, r - m)
in
    r
end

implement zwp_primary_selection_source_v1_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_zwp_primary_selection_source_v1_destroy)

implement wp_cursor_shape_manager_v1_get_pointer(out, m, self, cursor_shape_device, pointer) =
    message2(
        out,
        m,
        object_word(self),
        OP_wp_cursor_shape_manager_v1_get_pointer,
        object_word(cursor_shape_device),
        object_word(pointer)
    )

implement wp_cursor_shape_device_v1_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_wp_cursor_shape_device_v1_destroy)

implement wp_cursor_shape_device_v1_set_shape(out, m, self, serial, shape) =
    message2(out, m, object_word(self), OP_wp_cursor_shape_device_v1_set_shape, serial, shape)

implement zwp_linux_dmabuf_v1_create_params(out, m, self, params_id) =
    message1(
        out,
        m,
        object_word(self),
        OP_zwp_linux_dmabuf_v1_create_params,
        object_word(params_id)
    )

implement zwp_linux_dmabuf_v1_get_default_feedback(out, m, self, id) =
    message1(
        out,
        m,
        object_word(self),
        OP_zwp_linux_dmabuf_v1_get_default_feedback,
        object_word(id)
    )

implement zwp_linux_buffer_params_v1_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_zwp_linux_buffer_params_v1_destroy)

implement zwp_linux_buffer_params_v1_add(
    out,
    m,
    self,
    plane_idx,
    offset,
    stride,
    modifier_hi,
    modifier_lo
) =
    message5(
        out,
        m,
        object_word(self),
        OP_zwp_linux_buffer_params_v1_add,
        plane_idx,
        offset,
        stride,
        modifier_hi,
        modifier_lo
    )

implement zwp_linux_buffer_params_v1_create_immed(
    out,
    m,
    self,
    buffer_id,
    width,
    height,
    format,
    flags
) =
    message5(
        out,
        m,
        object_word(self),
        OP_zwp_linux_buffer_params_v1_create_immed,
        object_word(buffer_id),
        width,
        height,
        format,
        flags
    )

implement zwp_linux_dmabuf_feedback_v1_destroy(out, m, self) =
    message0(out, m, object_word(self), OP_zwp_linux_dmabuf_feedback_v1_destroy)

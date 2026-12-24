(* The numbers of the Wayland protocol, all of them, each under the name the protocol gives it
   (<interface>_<message>_<argument>). tests/win_wl/check_protocol.py reads this file and holds every number
   against the protocol's own description (tests/win_wl/protocol).

   A message is a run of 32-bit words: the object, the size and the message's number, the arguments. *)

(* ---- Interfaces ---- *)

stadef K_wl_display = 1
stadef K_wl_registry = 2
stadef K_wl_callback = 3
stadef K_wl_compositor = 4
stadef K_wl_shm = 5
stadef K_wl_shm_pool = 6
stadef K_wl_buffer = 7
stadef K_wl_surface = 8
stadef K_wl_seat = 9
stadef K_wl_pointer = 10
stadef K_wl_keyboard = 11
stadef K_wl_output = 12
stadef K_wl_data_device_manager = 13
stadef K_wl_data_device = 14
stadef K_wl_data_offer = 15
stadef K_wl_data_source = 16
stadef K_xdg_wm_base = 17
stadef K_xdg_surface = 18
stadef K_xdg_toplevel = 19
stadef K_zxdg_decoration_manager_v1 = 20
stadef K_zxdg_toplevel_decoration_v1 = 21
stadef K_wp_viewporter = 22
stadef K_wp_viewport = 23
stadef K_wp_fractional_scale_manager_v1 = 24
stadef K_wp_fractional_scale_v1 = 25
stadef K_zwp_primary_selection_device_manager_v1 = 26
stadef K_zwp_primary_selection_device_v1 = 27
stadef K_zwp_primary_selection_offer_v1 = 28
stadef K_zwp_primary_selection_source_v1 = 29
stadef K_wp_cursor_shape_manager_v1 = 30
stadef K_wp_cursor_shape_device_v1 = 31
stadef K_zwp_linux_dmabuf_v1 = 32
stadef K_zwp_linux_buffer_params_v1 = 33
stadef K_zwp_linux_dmabuf_feedback_v1 = 34

datatype Interface(int) =
    | IF_wl_display(K_wl_display) of ()
    | IF_wl_registry(K_wl_registry) of ()
    | IF_wl_callback(K_wl_callback) of ()
    | IF_wl_compositor(K_wl_compositor) of ()
    | IF_wl_shm(K_wl_shm) of ()
    | IF_wl_shm_pool(K_wl_shm_pool) of ()
    | IF_wl_buffer(K_wl_buffer) of ()
    | IF_wl_surface(K_wl_surface) of ()
    | IF_wl_seat(K_wl_seat) of ()
    | IF_wl_pointer(K_wl_pointer) of ()
    | IF_wl_keyboard(K_wl_keyboard) of ()
    | IF_wl_output(K_wl_output) of ()
    | IF_wl_data_device_manager(K_wl_data_device_manager) of ()
    | IF_wl_data_device(K_wl_data_device) of ()
    | IF_wl_data_offer(K_wl_data_offer) of ()
    | IF_wl_data_source(K_wl_data_source) of ()
    | IF_xdg_wm_base(K_xdg_wm_base) of ()
    | IF_xdg_surface(K_xdg_surface) of ()
    | IF_xdg_toplevel(K_xdg_toplevel) of ()
    | IF_zxdg_decoration_manager_v1(K_zxdg_decoration_manager_v1) of ()
    | IF_zxdg_toplevel_decoration_v1(K_zxdg_toplevel_decoration_v1) of ()
    | IF_wp_viewporter(K_wp_viewporter) of ()
    | IF_wp_viewport(K_wp_viewport) of ()
    | IF_wp_fractional_scale_manager_v1(K_wp_fractional_scale_manager_v1) of ()
    | IF_wp_fractional_scale_v1(K_wp_fractional_scale_v1) of ()
    | IF_zwp_primary_selection_device_manager_v1(K_zwp_primary_selection_device_manager_v1) of ()
    | IF_zwp_primary_selection_device_v1(K_zwp_primary_selection_device_v1) of ()
    | IF_zwp_primary_selection_offer_v1(K_zwp_primary_selection_offer_v1) of ()
    | IF_zwp_primary_selection_source_v1(K_zwp_primary_selection_source_v1) of ()
    | IF_wp_cursor_shape_manager_v1(K_wp_cursor_shape_manager_v1) of ()
    | IF_wp_cursor_shape_device_v1(K_wp_cursor_shape_device_v1) of ()
    | IF_zwp_linux_dmabuf_v1(K_zwp_linux_dmabuf_v1) of ()
    | IF_zwp_linux_buffer_params_v1(K_zwp_linux_buffer_params_v1) of ()
    | IF_zwp_linux_dmabuf_feedback_v1(K_zwp_linux_dmabuf_feedback_v1) of ()

typedef AnyInterface = [k:int] Interface(k)

(* ---- Versions ----
   LOW: below it the program can do nothing with the global. TOP: what is asked for of a compositor that has
   more; no request and no event of a later version is used. *)

#define LOW_wl_compositor 4
#define TOP_wl_compositor 6
#define LOW_wl_shm 1
#define TOP_wl_shm 1
#define LOW_xdg_wm_base 1
#define TOP_xdg_wm_base 1
#define LOW_wl_seat 5
#define TOP_wl_seat 8
#define LOW_wl_output 3
#define TOP_wl_output 3
#define LOW_wl_data_device_manager 2
#define TOP_wl_data_device_manager 2
#define LOW_zwp_primary_selection_device_manager_v1 1
#define TOP_zwp_primary_selection_device_manager_v1 1
#define LOW_zxdg_decoration_manager_v1 1
#define TOP_zxdg_decoration_manager_v1 1
#define LOW_wp_viewporter 1
#define TOP_wp_viewporter 1
#define LOW_wp_fractional_scale_manager_v1 1
#define TOP_wp_fractional_scale_manager_v1 1
#define LOW_wp_cursor_shape_manager_v1 1
#define TOP_wp_cursor_shape_manager_v1 1
#define LOW_zwp_linux_dmabuf_v1 4
#define TOP_zwp_linux_dmabuf_v1 4

(* ---- Requests ---- *)

#define OP_wl_display_sync 0
#define OP_wl_display_get_registry 1
#define OP_wl_registry_bind 0
#define OP_wl_compositor_create_surface 0
#define OP_wl_shm_create_pool 0
#define OP_wl_shm_pool_create_buffer 0
#define OP_wl_shm_pool_destroy 1
#define OP_wl_buffer_destroy 0
#define OP_wl_surface_attach 1
#define OP_wl_surface_commit 6
#define OP_wl_surface_set_buffer_scale 8
#define OP_wl_surface_damage_buffer 9
#define OP_wl_seat_get_pointer 0
#define OP_wl_seat_get_keyboard 1
#define OP_wl_seat_release 3
#define OP_wl_pointer_set_cursor 0
#define OP_wl_pointer_release 1
#define OP_wl_keyboard_release 0
#define OP_wl_output_release 0
#define OP_wl_data_device_manager_create_data_source 0
#define OP_wl_data_device_manager_get_data_device 1
#define OP_wl_data_device_set_selection 1
#define OP_wl_data_device_release 2
#define OP_wl_data_offer_receive 1
#define OP_wl_data_offer_destroy 2
#define OP_wl_data_source_offer 0
#define OP_wl_data_source_destroy 1
#define OP_xdg_wm_base_get_xdg_surface 2
#define OP_xdg_wm_base_pong 3
#define OP_xdg_surface_get_toplevel 1
#define OP_xdg_surface_ack_configure 4
#define OP_xdg_toplevel_set_title 2
#define OP_xdg_toplevel_set_app_id 3
#define OP_xdg_toplevel_set_min_size 8
#define OP_zxdg_decoration_manager_v1_get_toplevel_decoration 1
#define OP_zxdg_toplevel_decoration_v1_set_mode 1
#define OP_wp_viewporter_get_viewport 1
#define OP_wp_viewport_set_destination 2
#define OP_wp_fractional_scale_manager_v1_get_fractional_scale 1
#define OP_zwp_primary_selection_device_manager_v1_create_source 0
#define OP_zwp_primary_selection_device_manager_v1_get_device 1
#define OP_zwp_primary_selection_device_v1_set_selection 0
#define OP_zwp_primary_selection_device_v1_destroy 1
#define OP_zwp_primary_selection_offer_v1_receive 0
#define OP_zwp_primary_selection_offer_v1_destroy 1
#define OP_zwp_primary_selection_source_v1_offer 0
#define OP_zwp_primary_selection_source_v1_destroy 1
#define OP_wp_cursor_shape_manager_v1_get_pointer 1
#define OP_wp_cursor_shape_device_v1_destroy 0
#define OP_wp_cursor_shape_device_v1_set_shape 1
#define OP_zwp_linux_dmabuf_v1_create_params 1
#define OP_zwp_linux_dmabuf_v1_get_default_feedback 2
#define OP_zwp_linux_buffer_params_v1_destroy 0
#define OP_zwp_linux_buffer_params_v1_add 1
#define OP_zwp_linux_buffer_params_v1_create_immed 3
#define OP_zwp_linux_dmabuf_feedback_v1_destroy 0

(* ---- Events ----
   EV: the event's number. LEN: the words it has at least. AT: the word an argument is in, for one that has the
   same place in every such message; of a text or an array it is the word that counts its bytes. *)

#define EV_wl_display_error 0
#define LEN_wl_display_error 5
#define AT_wl_display_error_object_id 2
#define AT_wl_display_error_code 3
#define AT_wl_display_error_message 4
#define EV_wl_display_delete_id 1
#define LEN_wl_display_delete_id 3
#define AT_wl_display_delete_id_id 2
#define EV_wl_registry_global 0
#define LEN_wl_registry_global 5
#define AT_wl_registry_global_name 2
#define AT_wl_registry_global_interface 3
#define EV_wl_registry_global_remove 1
#define LEN_wl_registry_global_remove 3
#define AT_wl_registry_global_remove_name 2
#define EV_wl_callback_done 0
#define EV_wl_buffer_release 0
#define EV_wl_surface_enter 0
#define LEN_wl_surface_enter 3
#define AT_wl_surface_enter_output 2
#define EV_wl_surface_leave 1
#define LEN_wl_surface_leave 3
#define AT_wl_surface_leave_output 2
#define EV_wl_surface_preferred_buffer_scale 2
#define LEN_wl_surface_preferred_buffer_scale 3
#define AT_wl_surface_preferred_buffer_scale_factor 2
#define EV_wl_seat_capabilities 0
#define LEN_wl_seat_capabilities 3
#define AT_wl_seat_capabilities_capabilities 2
#define EV_wl_pointer_enter 0
#define LEN_wl_pointer_enter 6
#define AT_wl_pointer_enter_serial 2
#define AT_wl_pointer_enter_surface_x 4
#define AT_wl_pointer_enter_surface_y 5
#define EV_wl_pointer_leave 1
#define EV_wl_pointer_motion 2
#define LEN_wl_pointer_motion 5
#define AT_wl_pointer_motion_surface_x 3
#define AT_wl_pointer_motion_surface_y 4
#define EV_wl_pointer_button 3
#define LEN_wl_pointer_button 6
#define AT_wl_pointer_button_serial 2
#define AT_wl_pointer_button_button 4
#define AT_wl_pointer_button_state 5
#define EV_wl_pointer_axis 4
#define LEN_wl_pointer_axis 5
#define AT_wl_pointer_axis_axis 3
#define AT_wl_pointer_axis_value 4
#define EV_wl_pointer_frame 5
#define EV_wl_pointer_axis_discrete 8
#define LEN_wl_pointer_axis_discrete 4
#define AT_wl_pointer_axis_discrete_axis 2
#define AT_wl_pointer_axis_discrete_discrete 3
#define EV_wl_pointer_axis_value120 9
#define LEN_wl_pointer_axis_value120 4
#define AT_wl_pointer_axis_value120_axis 2
#define AT_wl_pointer_axis_value120_value120 3
#define EV_wl_keyboard_keymap 0
#define LEN_wl_keyboard_keymap 4
#define AT_wl_keyboard_keymap_format 2
#define AT_wl_keyboard_keymap_size 3
#define EV_wl_keyboard_enter 1
#define LEN_wl_keyboard_enter 5
#define AT_wl_keyboard_enter_serial 2
#define EV_wl_keyboard_leave 2
#define EV_wl_keyboard_key 3
#define LEN_wl_keyboard_key 6
#define AT_wl_keyboard_key_serial 2
#define AT_wl_keyboard_key_key 4
#define AT_wl_keyboard_key_state 5
#define EV_wl_keyboard_modifiers 4
#define LEN_wl_keyboard_modifiers 7
#define AT_wl_keyboard_modifiers_mods_depressed 3
#define AT_wl_keyboard_modifiers_mods_latched 4
#define AT_wl_keyboard_modifiers_mods_locked 5
#define AT_wl_keyboard_modifiers_group 6
#define EV_wl_keyboard_repeat_info 5
#define LEN_wl_keyboard_repeat_info 4
#define AT_wl_keyboard_repeat_info_rate 2
#define AT_wl_keyboard_repeat_info_delay 3
#define EV_wl_output_scale 3
#define LEN_wl_output_scale 3
#define AT_wl_output_scale_factor 2
#define EV_wl_data_device_data_offer 0
#define LEN_wl_data_device_data_offer 3
#define AT_wl_data_device_data_offer_id 2
#define EV_wl_data_device_enter 1
#define LEN_wl_data_device_enter 7
#define AT_wl_data_device_enter_id 6
#define EV_wl_data_device_leave 2
#define EV_wl_data_device_drop 4
#define EV_wl_data_device_selection 5
#define LEN_wl_data_device_selection 3
#define AT_wl_data_device_selection_id 2
#define EV_wl_data_offer_offer 0
#define LEN_wl_data_offer_offer 3
#define AT_wl_data_offer_offer_mime_type 2
#define EV_wl_data_source_send 1
#define LEN_wl_data_source_send 3
#define AT_wl_data_source_send_mime_type 2
#define EV_wl_data_source_cancelled 2
#define EV_xdg_wm_base_ping 0
#define LEN_xdg_wm_base_ping 3
#define AT_xdg_wm_base_ping_serial 2
#define EV_xdg_surface_configure 0
#define LEN_xdg_surface_configure 3
#define AT_xdg_surface_configure_serial 2
#define EV_xdg_toplevel_configure 0
#define LEN_xdg_toplevel_configure 5
#define AT_xdg_toplevel_configure_width 2
#define AT_xdg_toplevel_configure_height 3
#define AT_xdg_toplevel_configure_states 4
#define EV_xdg_toplevel_close 1
#define EV_zxdg_toplevel_decoration_v1_configure 0
#define LEN_zxdg_toplevel_decoration_v1_configure 3
#define AT_zxdg_toplevel_decoration_v1_configure_mode 2
#define EV_wp_fractional_scale_v1_preferred_scale 0
#define LEN_wp_fractional_scale_v1_preferred_scale 3
#define AT_wp_fractional_scale_v1_preferred_scale_scale 2
#define EV_zwp_primary_selection_device_v1_data_offer 0
#define LEN_zwp_primary_selection_device_v1_data_offer 3
#define AT_zwp_primary_selection_device_v1_data_offer_offer 2
#define EV_zwp_primary_selection_device_v1_selection 1
#define LEN_zwp_primary_selection_device_v1_selection 3
#define AT_zwp_primary_selection_device_v1_selection_id 2
#define EV_zwp_primary_selection_offer_v1_offer 0
#define LEN_zwp_primary_selection_offer_v1_offer 3
#define AT_zwp_primary_selection_offer_v1_offer_mime_type 2
#define EV_zwp_primary_selection_source_v1_send 0
#define LEN_zwp_primary_selection_source_v1_send 3
#define AT_zwp_primary_selection_source_v1_send_mime_type 2
#define EV_zwp_primary_selection_source_v1_cancelled 1
#define EV_zwp_linux_buffer_params_v1_failed 1
#define EV_zwp_linux_dmabuf_feedback_v1_done 0
#define EV_zwp_linux_dmabuf_feedback_v1_format_table 1
#define LEN_zwp_linux_dmabuf_feedback_v1_format_table 3
#define AT_zwp_linux_dmabuf_feedback_v1_format_table_size 2
#define EV_zwp_linux_dmabuf_feedback_v1_main_device 2
#define LEN_zwp_linux_dmabuf_feedback_v1_main_device 3
#define AT_zwp_linux_dmabuf_feedback_v1_main_device_device 2
#define EV_zwp_linux_dmabuf_feedback_v1_tranche_target_device 4
#define LEN_zwp_linux_dmabuf_feedback_v1_tranche_target_device 3
#define AT_zwp_linux_dmabuf_feedback_v1_tranche_target_device_device 2
#define EV_zwp_linux_dmabuf_feedback_v1_tranche_formats 5
#define LEN_zwp_linux_dmabuf_feedback_v1_tranche_formats 3
#define AT_zwp_linux_dmabuf_feedback_v1_tranche_formats_indices 2

(* ---- Values ---- *)

#define EN_wl_seat_capability_pointer 1
#define EN_wl_seat_capability_keyboard 2
#define EN_wl_pointer_button_state_pressed 1
#define EN_wl_pointer_axis_vertical_scroll 0
#define EN_wl_keyboard_keymap_format_xkb_v1 1
#define EN_wl_keyboard_key_state_pressed 1
#define EN_wl_keyboard_key_state_released 0
#define EN_wl_shm_format_argb8888 0
#define EN_wl_shm_format_xrgb8888 1
#define EN_zxdg_toplevel_decoration_v1_mode_server_side 2
#define EN_xdg_toplevel_state_maximized 1
#define EN_xdg_toplevel_state_fullscreen 2
#define EN_wp_cursor_shape_device_v1_shape_default 1

(* The buttons of a pointer, by the numbers of the Linux kernel (linux/input-event-codes.h), which the
   protocol uses. *)
#define BTN_LEFT 272
#define BTN_RIGHT 273
#define BTN_MIDDLE 274

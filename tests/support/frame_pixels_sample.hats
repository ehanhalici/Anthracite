(* What frame_pixels_gl.dats, frame_pixels_cpu.dats and frame_pixels_dx.dats share. *)
fun frame_box_failed(): void = let
    val () = prerrln!("frame_pixels: a box beside the frame, or more pixels than there is room for")
in
    anth_die_void()
end

implement frame_sample_read(r, w, h, b) = let
    val () = buf_index_borrow(b)
    val () = frame_pixels_read(r, 20, 460 - h, w, h, b)
in
    buf_unindex_borrow(b)
end

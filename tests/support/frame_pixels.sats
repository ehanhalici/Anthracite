(* The pixels of the frame that is drawn, for a test to look at. Implemented for each drawing:
   frame_pixels_gl.dats, frame_pixels_cpu.dats, frame_pixels_dx.dats. *)
staload "mem.sats"
staload "gfx/gfx.sats"

(* The w x h pixels at (x, y) of the frame flushed last, into the first 4 * w * h bytes of b: red, green,
   blue, alpha. As OpenGL tells them, x and y count from the lower left corner of the frame and the rows
   go up. A box that is not inside the frame, or has more pixels than b has room for, ends the test. *)
fun frame_pixels_read{n:nat}(r: !Rend, x: int, y: int, w: int, h: int, b: !BufN(n)): void
(* The same of the w x h pixels whose upper left corner is (20, 20) in a frame of 480 rows, where most
   tests draw. *)
fun frame_sample_read(r: !Rend, w: int, h: int, b: !Buf): void
(* The frame is drawn: nothing of it is still to be worked on, by the graphics card or here. *)
fun frame_finish(r: !Rend): void

(* Named kinds for public int results that are signed by nature or cannot be
   proven at the read, so a bare `int` on a public face says why it is plain.
   ATS022 counts bare `int` returns on public .sats faces; these names do not
   count. They are documentation only: each is plain `int` to the solver.
   Do not reach for one when the value can be proven `[n:nat] int(n)` or carries
   a ~1 sentinel (that is a range type, ATS020). *)

(* A horizontal / vertical pixel coordinate on screen; negative left of or above
   the pane (a column scrolled past the edge). *)
typedef ScreenX = int
typedef ScreenY = int

(* A signed pixel difference (scroll step, drag delta). *)
typedef PixelDelta = int

(* A signed difference in font design units (variation deltas): its range is
   set by the font file, not by the screen. *)
typedef FontUnitDelta = int

(* A byte offset read back from a stored word that callers write unchecked;
   the reader cannot prove its range. *)
typedef ByteOffset = int

(* A raw stored word (flags, aux slots) whose meaning belongs to the caller. *)
typedef StoredWord = int

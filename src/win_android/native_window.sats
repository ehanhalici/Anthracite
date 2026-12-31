(* The window of Android a surface of EGL draws into (ANativeWindow). No header of Android comes with this file. *)

(* The right to the window at l: Java hands one over (win_android/android_link.sats), and only its release takes it
   back. It is a linear proof, erased at compile time. *)
absview WindowHeld(l:addr)

(* What a system with apps tells one beside the events of its window. Data: the window backend makes it (win/win_events.sats
   plat_news), src/ingress hands it on, the application does what it asks. *)
staload "mem.sats"
staload "win/text_field.sats"
staload "win/touch.sats"

datavtype SystemNews =
    (* nothing: the desktops have no such news *)
    | NewsNone of ()
    (* the program goes behind the others, where the system may end it without another word *)
    | NewsRest of ()
    (* it is before the user again *)
    | NewsFront of ()
    (* the user goes one step back, out of what is open last *)
    | NewsBack of ()
    (* the folder at the path is open to the program now, as was asked (os/desktop.sats folder_ask) *)
    | NewsFolder of (Buf)
    (* the keyboard put the text there (win/win.sats plat_field) *)
    | NewsEdit of (FieldEdit, Buf)
    (* a finger did that; a short touch is no news but a press and a release of the left button *)
    | NewsTouch of (Gesture)

fun system_news_free(news: SystemNews):<1> void

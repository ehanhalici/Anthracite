(* ASCII byte tests shared by the parsers and the views over document text. Each is one
   comparison chain over int, so the compiler inlines it into the scan that calls it. A newline
   is not a space or tab here: callers that treat \r or \n as blank test those bytes themselves. *)

fun is_space_tab(b: int): bool = ieq(b, CHAR_SPACE) orelse ieq(b, CHAR_TAB)

fun is_ascii_digit(b: int): bool = ige(b, CHAR_ZERO) andalso ile(b, CHAR_NINE)

fun is_ascii_alpha(b: int): bool =
    (ige(b, CHAR_UPPER_A) andalso ile(b, CHAR_UPPER_Z))
        orelse (ige(b, CHAR_LOWER_A) andalso ile(b, CHAR_LOWER_Z))

(* The command line of Windows is one text: where its words start and end is told here as CommandLineToArgvW tells
   it. That one is in a library a program without a window does not link, and it gives its words in memory the
   caller has to free. Pure: no call is made. *)

(* The room of a command line: the longest there is, 32767 units, as UTF-8. *)
stadef LINE_BYTES = 131072

macdef LINE_BYTES = 131072

(* The number itself stands here: patsopt gives a C array no size by a name for it. *)
typedef LineBytes = @[byte][131072]

(* The most words told. *)
stadef WORDS_MAX = 63

macdef WORDS_MAX = 63

(* Where each word starts. *)
typedef WordStarts = @[natLt(LINE_BYTES)][WORDS_MAX]

(* The first size bytes of line, no 0 among them, are the command line; afterwards its words stand there without their
   quotes, each with a 0 behind it, and starts has where. How many there are; those behind the last that has room in
   starts are left out. The first is the program: a '"' at its start ends it with the next, and otherwise a space or
   a tab does. In the others a '\' is one, but before a '"': 2n of them are n and the '"' opens or closes a
   quoted part, 2n + 1 are n and the '"' is one of the word; of three '"' in a row the last is one. *)
fun command_words{s:nat | s < LINE_BYTES}(
    line: &LineBytes,
    size: int(s),
    starts: &WordStarts
):<!wrt> natLte(WORDS_MAX)

(* The word at start becomes one of the program: every '\' in it a '/', but in one that starts with a '-', which is no path. *)
fun word_as_path(line: &LineBytes, start: natLt(LINE_BYTES)):<!wrt> void
(* The bytes of the word at start, without the 0 behind it. *)
fun word_size{s:nat | s < LINE_BYTES}(
    line: &LineBytes,
    start: int(s)
):<> [n:nat | s + n <= LINE_BYTES] int(n)

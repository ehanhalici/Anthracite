(* Shared two-state flag type. Boolean-like integer arguments (0/1) are
   replaced by this datatype across the code base so that call sites
   cannot pass arbitrary integers where a flag is expected. *)

datatype Toggle =
      Off
    | On

(* The answer of a comparison as data. *)
fun toggle_of(b: bool): Toggle
fun is_on(t: Toggle): bool
fun is_off(t: Toggle): bool
fun toggle_int(t: Toggle): [c:nat | c <= 1] int(c)

(* What a tree row's kind word says. The index is the word it is stored as. *)
datatype DirMarkOf(int) =
    | DirNo(0) of ()
    | DirYes(1) of ()
    | DirAsk(2) of ()

typedef DirMark = [k:nat | k <= 2] DirMarkOf(k)

(* The mark of a stored word: the one it was written from, DirAsk for a word that is no mark. *)
fun dir_mark_of{n:int}(
    n: int(n)
): [k:nat | k <= 2; (k == n) || (k == 2 && (n < 0 || n > 2))] DirMarkOf(k)
fun dir_mark_int{k:int}(k: DirMarkOf(k)): [0 <= k; k <= 2] int(k)
fun is_dir_mark(a: DirMark, b: DirMark): bool

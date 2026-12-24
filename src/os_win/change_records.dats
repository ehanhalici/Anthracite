#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"

staload "foundation/arith.sats"
staload "mem.sats"
staload "os_win/change_records.sats"
staload "os_win/files_path.sats"
staload "os_win/files_records.sats"

(* FILE_NOTIFY_INFORMATION: where its words are and where its name starts. *)
macdef RECORD_ACTION = 4
macdef RECORD_NAME_BYTES = 8

stadef RECORD_HEAD = 12

macdef RECORD_HEAD = 12

macdef CHAR_DOT = 46
macdef CHAR_SLASH = 47
macdef CHAR_TILDE = 126

implement told_free(changes) = let
    fun freed{n:nat} .<n>. (xs: Told(n)):<!ntm,!ref,!wrt> void =
        case+ xs of
        | ~ToldNil() => ()
        | ~ToldCons(path, _, rest) => let
                val () = buf_free(path)
            in
                freed(rest)
            end
in
    freed(changes)
end

(* ---- Paths --------------------------------------------------------------------------------- *)

(* Whether a part of the path starts with a '.', from the one at i on. *)
fun has_dot_part{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    path: !BufN(n),
    i: int(i),
    t: int(t),
    after_slash: natLte(1)
):<> bool =
    if i >= t then
        false
    else let
        val c = bufn_get(path, i)
    in
        if c = CHAR_SLASH then
            has_dot_part(path, i + 1, t, 1)
        else if after_slash = 1 then (
            if c = CHAR_DOT then
                true
            else
                has_dot_part(path, i + 1, t, 0)
        ) else
            has_dot_part(path, i + 1, t, 0)
    end

fun part_end{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    path: !BufN(n),
    i: int(i),
    t: int(t)
):<> [r:nat | i <= r; r <= t] int(r) =
    if i >= t then
        i
    else if bufn_get(path, i) = CHAR_SLASH then
        i
    else
        part_end(path, i + 1, t)

(* Where the first '.' of the part is, or its end. *)
fun stem_end{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    path: !BufN(n),
    i: int(i),
    t: int(t)
):<> [r:nat | i <= r; r <= t] int(r) =
    if i >= t then
        i
    else if bufn_get(path, i) = CHAR_DOT then
        i
    else
        stem_end(path, i + 1, t)

(* Whether the bytes from i to t are a '~' and digits, at least one of them. *)
fun is_numbered{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    path: !BufN(n),
    i: int(i),
    t: int(t)
):<> bool =
    if t <= i then
        false
    else let
        val c = bufn_get(path, i)
    in
        if c = CHAR_TILDE then
            are_digits(path, i + 1, t)
        else
            is_numbered(path, i + 1, t)
    end

and are_digits{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    path: !BufN(n),
    i: int(i),
    t: int(t)
):<> bool =
    if i >= t then
        false
    else let
        val c = bufn_get(path, i)
    in
        if c < 48 then
            false
        else if c > 57 then
            false
        else if i + 1 = t then
            true
        else
            are_digits(path, i + 1, t)
    end

(* At most 8 bytes that end in a '~' and a number, and at most 3 behind a '.'. *)
fn is_short_name{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n}(
    path: !BufN(n),
    i: int(i),
    t: int(t)
):<> bool = let
    val stem = stem_end(path, i, t)
in
    if stem - i > 8 then
        false
    else if t - stem > 4 then
        false
    else
        is_numbered(path, i, stem)
end

(* How much of the path is told: all of it, or what is before the first part with a short name, without the '/'. *)
fun told_size{n:nat | n <= SZ_MAX}{i,t:nat | i <= t; t <= n} .<t-i>. (
    path: !BufN(n),
    i: int(i),
    t: int(t)
):<> [r:nat | r <= t] int(r) = let
    val e = part_end(path, i, t)
in
    if is_short_name(path, i, e) then
        (if i > 0 then i - 1 else 0)
    else if e >= t then
        t
    else
        told_size(path, e + 1, t)
end

datatype PathUse =
    | PathWhole
    (* it was cut to the directory that holds the change *)
    | PathCut
    | PathLeftOut

(* The path as the program is told it, a C string. *)
fn path_used(path: !Buf):<!ntm,!ref,!wrt> PathUse = let
    val () = path_from_system(path)
    val size = buf_len(path)
    val () = buf_index_borrow(path)
    val t = bufn_len(path)
    val dot = has_dot_part(path, 0, t, 1)
    val keep = told_size(path, 0, t)
    val () = buf_unindex_borrow(path)
in
    if dot then
        PathLeftOut()
    else if keep < size then let
        val () = buf_truncate(path, keep)
        val () = buf_terminate(path)
    in
        PathCut()
    end else
        PathWhole()
end

(* ---- Changes of one path ----------------------------------------------------------------------- *)

(* The changes looked back at for the same path: those of one call of the system stand close together, and a path told
   once more than needed does no harm. *)
macdef LOOK_BACK = 256

datatype MetBefore =
    | MetNot
    | MetCame
    | MetWent
    | MetWritten
    | MetName

fn met_as(kind: ChangeKind):<> MetBefore =
    case+ kind of
    | ChangeCame() => MetCame()
    | ChangeWent() => MetWent()
    | ChangeWritten() => MetWritten()
    | ChangeNamedAway() => MetName()
    | ChangeNamedHere() => MetName()

fn is_same_path(a: !Buf, b: !Buf):<> bool =
    if buf_len(a) = buf_len(b) then
        buf_range_eq(a, 0, b, 0, buf_len(a))
    else
        false

fun last_of{n,k:nat} .<k>. (changes: !Told(n), path: !Buf, left: int(k)):<> MetBefore =
    if left = 0 then
        MetNot()
    else
        case+ changes of
        | ToldNil() => MetNot()
        | ToldCons(p, kind, rest) =>
            if is_same_path(p, path) then
                met_as(kind)
            else
                last_of(rest, path, left - 1)

(* The changes met, the last of them first, in front of the others again. *)
fun put_in_front{m,n:nat} .<m>. (met: Told(m), rest: Told(n)):<!wrt> Told(m + n) =
    case+ met of
    | ~ToldNil() => rest
    | ~ToldCons(path, kind, before) => put_in_front(before, ToldCons(path, kind, rest))

(* The last change of the path is one of that kind now; met is what was looked at before it. *)
fun last_set{n,m,k:nat} .<k>. (
    changes: Told(n),
    met: Told(m),
    path: !Buf,
    kind: ChangeKind,
    left: int(k)
):<!wrt> Told(m + n) =
    if left > 0 then
        case+ changes of
        | ~ToldNil() => put_in_front(met, ToldNil())
        | ~ToldCons(p, k, rest) =>
            if is_same_path(p, path) then
                put_in_front(met, ToldCons(p, kind, rest))
            else
                last_set(rest, ToldCons(p, k, met), path, kind, left - 1)
    else
        put_in_front(met, changes)

(* What becomes of a change after the last one of the same path. *)
datatype NextOfPath =
    | NextAdded
    | NextInstead
    | NextNone

fn next_of_path(before: MetBefore, kind: ChangeKind):<> NextOfPath =
    case+ kind of
    | ChangeWritten() => (
            case+ before of
            | MetNot() => NextAdded()
            | MetCame() => NextNone()
            | MetWent() => NextAdded()
            | MetWritten() => NextNone()
            | MetName() => NextNone()
        )
    | ChangeCame() => (
            case+ before of
            | MetNot() => NextAdded()
            | MetCame() => NextNone()
            | MetWent() => NextInstead()
            | MetWritten() => NextInstead()
            | MetName() => NextAdded()
        )
    | ChangeNamedHere() => (
            case+ before of
            | MetNot() => NextAdded()
            | MetCame() => NextAdded()
            | MetWent() => NextInstead()
            | MetWritten() => NextInstead()
            | MetName() => NextAdded()
        )
    | ChangeWent() => (
            case+ before of
            | MetNot() => NextAdded()
            | MetCame() => NextAdded()
            | MetWent() => NextAdded()
            | MetWritten() => NextInstead()
            | MetName() => NextAdded()
        )
    | ChangeNamedAway() => (
            case+ before of
            | MetNot() => NextAdded()
            | MetCame() => NextAdded()
            | MetWent() => NextAdded()
            | MetWritten() => NextInstead()
            | MetName() => NextAdded()
        )

fn some_missed(telling: &Telling >> _):<!wrt> void = telling.whole := TellsSome()

fn change_added(telling: &Telling >> _, path: Buf, kind: ChangeKind):<!ntm,!ref,!wrt> void =
    if telling.count >= CHANGES_MAX then let
        val () = buf_free(path)
    in
        some_missed(telling)
    end else let
        val () = telling.changes := ToldCons(path, kind, telling.changes)
    in
        telling.count := telling.count + 1
    end

fn change_told(telling: &Telling >> _, path: Buf, kind: ChangeKind):<!ntm,!ref,!wrt> void =
    case+ next_of_path(last_of(telling.changes, path, LOOK_BACK), kind) of
    | NextAdded() => change_added(telling, path, kind)
    | NextNone() => buf_free(path)
    | NextInstead() => let
            val () = telling.changes := last_set(telling.changes, ToldNil(), path, kind, LOOK_BACK)
        in
            buf_free(path)
        end

(* ---- Records -------------------------------------------------------------------------------------- *)

fn record_told{m,o,k:nat | o + k <= m; m <= SZ_MAX}(
    bytes: &(@[byte][m]),
    o: int(o),
    k: int(k),
    kind: ChangeKind,
    telling: &Telling >> _
):<1> void =
    case+ name_at(bytes, o, k) of
    | ~NameUntold() => some_missed(telling)
    | ~NameRead(path) => (
            case+ path_used(path) of
            | PathLeftOut() => buf_free(path)
            | PathWhole() => change_told(telling, path, kind)
            | PathCut() => change_told(telling, path, ChangeCame())
        )

(* What the record at o says happened: FILE_ACTION_ADDED and the four after it (winnt.h). *)
fn action_told{m,o,k:nat | o + RECORD_HEAD + k <= m; m <= SZ_MAX}(
    bytes: &(@[byte][m]),
    o: int(o),
    k: int(k),
    telling: &Telling >> _
):<1> void =
    case+ word_at(bytes, o + RECORD_ACTION) of
    | 1 => record_told(bytes, o + RECORD_HEAD, k, ChangeCame(), telling)
    | 2 => record_told(bytes, o + RECORD_HEAD, k, ChangeWent(), telling)
    | 3 => record_told(bytes, o + RECORD_HEAD, k, ChangeWritten(), telling)
    | 4 => record_told(bytes, o + RECORD_HEAD, k, ChangeNamedAway(), telling)
    | 5 => record_told(bytes, o + RECORD_HEAD, k, ChangeNamedHere(), telling)
    | _ => some_missed(telling)

fun records_from{m,t:nat | t <= m; m <= SZ_MAX}{o:nat | o + RECORD_HEAD <= t} .<t-o>. (
    bytes: &(@[byte][m]),
    t: int(t),
    o: int(o),
    telling: &Telling >> _
):<1> void = let
    val k = record_name_bytes(bytes, t, RECORD_HEAD, RECORD_NAME_BYTES, o)
in
    if k < 0 then
        some_missed(telling)
    else let
        val () = action_told(bytes, o, k, telling)
        val next = record_next(bytes, t, RECORD_HEAD, o)
    in
        if next < 0 then
            some_missed(telling)
        else if next > 0 then
            records_from(bytes, t, next, telling)
    end
end

implement records_told(bytes, t, telling) =
    if t >= RECORD_HEAD then
        records_from(bytes, t, 0, telling)
    else
        some_missed(telling)

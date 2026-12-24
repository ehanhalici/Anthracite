(* The files of the system in memory (tests/os_memory): a table of entries, each with its name and the
   directory it lies in. Names and contents are bytes; nothing here knows a real system. Every function
   works on the tree it is handed. *)
staload "mem.sats"
staload "foundation/arith.sats"
staload "effect/need.sats"

(* An entry by its number, which no later entry gets again; NO_NODE is none. *)
typedef NodeId = Sz

macdef NO_NODE = 0
macdef ROOT_NODE = 1

datatype NodeKind =
    | NodeFile
    | NodeDir
    | NodeLink

(* The creation time kept with a file, when one is. *)
typedef KeptTime = @{
    is_kept = bool,
    seconds = llint,
    nanoseconds = SubSecond
}

(* modified and born are readings of the tree's own clock, which goes on by one at each change. *)
typedef NodeTimes = @{
    modified = Sz,
    born = Sz,
    kept = KeptTime
}

(* number, directory, name, kind, contents (of a link: the path it names), times *)
datavtype Node =
    NodeOf of (NodeId, NodeId, Buf, NodeKind, Buf, NodeTimes)

datavtype Nodes(int) =
    | NodesNil(0) of ()
    | {n:nat} NodesCons(n + 1) of (Node, Nodes(n))

(* the entries, the number of the next one, the clock *)
datavtype Tree =
    {n:nat} TreeOf of (Nodes(n), NodeId, Sz)

(* What is at a place. *)
datatype NodeIs =
    | IsNothing
    | IsFile
    | IsDir
    | IsLink

(* Whether a path that ends at a symbolic link means the link or what it names. *)
datatype LastLink =
    | LinkFollowed
    | LinkItself

(* A longer name is refused, as every system the program runs on does. *)
macdef NODE_NAME_MAX = 255

(* The root alone. *)
fun tree_make():<1> Tree
fun tree_free(t: Tree):<1> void

fun buf_same(a: !Buf, b: !Buf):<> bool
(* The bytes of b from from to to, as a C string of its own. *)
fun buf_part{f,t:nat}(b: !Buf, from: int(f), to: int(t)):<1> Buf

(* The entry at a path, or in dir under name; NO_NODE when there is none. *)
fun tree_at(t: !Tree, path: string, last: LastLink):<1> NodeId
fun tree_in(t: !Tree, dir: NodeId, name: !Buf):<1> NodeId
fun tree_is(t: !Tree, id: NodeId):<1> NodeIs
(* The directory the last part of path lies in and that part: NO_NODE when an entry of that path cannot
   be (no such directory, no name, or one that is too long). *)
fun tree_place(t: !Tree, path: string):<1> @(NodeId, Buf)
(* The path of an entry from the root. *)
fun tree_path(t: !Tree, id: NodeId):<1> Buf
fun tree_is_empty(t: !Tree, dir: NodeId):<1> bool
(* Whether id is above or lies, however deep, in it. *)
fun tree_is_below(t: !Tree, id: NodeId, above: NodeId):<1> bool

fun tree_bytes(t: !Tree, id: NodeId):<1> Option_vt(Buf)
fun tree_times(t: !Tree, id: NodeId):<1> Option_vt(NodeTimes)

(* A new entry; the caller has seen that the place is free. *)
fun tree_add(t: !Tree >> _, dir: NodeId, name: Buf, kind: NodeKind, bytes: Buf):<1> NodeId
fun tree_drop(t: !Tree >> _, id: NodeId):<1> void
fun tree_move(t: !Tree >> _, id: NodeId, dir: NodeId, name: Buf):<1> void
(* Other contents for the same entry. *)
fun tree_rewrite(t: !Tree >> _, id: NodeId, bytes: Buf):<1> void
fun tree_keep(t: !Tree >> _, id: NodeId, seconds: llint, nanoseconds: SubSecond):<1> void

(* The names in a directory with their kinds, the entry changed last first. *)
datavtype Names(int) =
    | NamesNil(0) of ()
    | {n:nat} NamesCons(n + 1) of (Buf, NodeKind, Names(n))

fun tree_names(t: !Tree, dir: NodeId):<1> [n:nat] Names(n)
fun names_free{n:nat}(xs: Names(n)):<1> void

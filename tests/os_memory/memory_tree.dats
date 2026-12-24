#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "foundation/arith_strict.hats"
staload "mem.sats"
staload "foundation/arith.sats"
staload "foundation/budget.sats"
staload _ = "foundation/budget.dats"
staload "effect/need.sats"
staload "os_memory/memory_tree.sats"

macdef SLASH = 47
macdef DOT = 46

(* The steps of one path: its parts and those of the links met. More of them is a circle of links. *)
macdef PATH_STEPS = 20000

(* ---- Bytes --------------------------------------------------------------------- *)

implement buf_same(a, b) = let
    val n = buf_len(a)
in
    buf_len(b) = n andalso buf_range_eq(a, 0, b, 0, n)
end

implement buf_part(b, from, to) = let
    var part: Buf = buf_make(16)
    val () = buf_terminate(b)
    val () = buf_push_cstr_range(part, buf_cstr(b), from, to)
    val () = buf_terminate(part)
in
    part
end

fn buf_pushed(b: &Buf >> _, more: !Buf):<1> void = let
    val () = buf_index_borrow(more)
    val () = buf_append_whole(b, more)
in
    buf_unindex_borrow(more)
end

(* The one or two dots a directory names itself and the one around it with. *)
fn is_one_dot(name: !Buf):<> bool = buf_len(name) = 1 andalso buf_byte_is(name, 0, DOT)

fn is_two_dots(name: !Buf):<> bool =
    buf_len(name) = 2 andalso buf_byte_is(name, 0, DOT) andalso buf_byte_is(name, 1, DOT)

(* ---- The table ----------------------------------------------------------------- *)

macdef NEVER_KEPT = @{is_kept = false, seconds = 0LL, nanoseconds = 0}

fn next_of(n: Sz):<> Sz = if n < SZ_MAX_VALUE then n + 1 else n

fun nodes_free{n:nat} .<n>. (xs: Nodes(n)):<1> void =
    case+ xs of
    | ~NodesNil() => ()
    | ~NodesCons(~NodeOf(_, _, name, _, bytes, _), rest) => let
            val () = buf_free(name)
            val () = buf_free(bytes)
        in
            nodes_free(rest)
        end

implement tree_make() = let
    val times: NodeTimes = @{modified = 0, born = 0, kept = NEVER_KEPT}
    val root = NodeOf(ROOT_NODE, NO_NODE, need_path(""), NodeDir(), need_path(""), times)
in
    TreeOf(NodesCons(root, NodesNil()), next_of(ROOT_NODE), 1)
end

implement tree_free(t) = let
    val+ ~TreeOf(nodes, _, _) = t
in
    nodes_free(nodes)
end

(* The entry name of the directory dir. *)
fun nodes_in{n:nat} .<n>. (xs: !Nodes(n), dir: NodeId, name: !Buf):<1> NodeId =
    case+ xs of
    | NodesNil() => NO_NODE
    | NodesCons(NodeOf(id, parent, own, _, _, _), rest) =>
        if parent <> dir then
            nodes_in(rest, dir, name)
        else if buf_same(own, name) then
            id
        else
            nodes_in(rest, dir, name)

fun nodes_is{n:nat} .<n>. (xs: !Nodes(n), wanted: NodeId):<1> NodeIs =
    case+ xs of
    | NodesNil() => IsNothing()
    | NodesCons(NodeOf(id, _, _, kind, _, _), rest) =>
        if id <> wanted then
            nodes_is(rest, wanted)
        else
            case+ kind of
            | NodeFile() => IsFile()
            | NodeDir() => IsDir()
            | NodeLink() => IsLink()

(* The directory of an entry; NO_NODE for the root and for no entry. *)
fun nodes_above{n:nat} .<n>. (xs: !Nodes(n), wanted: NodeId):<1> NodeId =
    case+ xs of
    | NodesNil() => NO_NODE
    | NodesCons(NodeOf(id, parent, _, _, _, _), rest) =>
        if id = wanted then
            parent
        else
            nodes_above(rest, wanted)

fun nodes_bytes{n:nat} .<n>. (xs: !Nodes(n), wanted: NodeId):<1> Option_vt(Buf) =
    case+ xs of
    | NodesNil() => None_vt()
    | NodesCons(NodeOf(id, _, _, _, bytes, _), rest) =>
        if id = wanted then
            Some_vt(buf_clone(bytes, 1))
        else
            nodes_bytes(rest, wanted)

fun nodes_times{n:nat} .<n>. (xs: !Nodes(n), wanted: NodeId):<1> Option_vt(NodeTimes) =
    case+ xs of
    | NodesNil() => None_vt()
    | NodesCons(NodeOf(id, _, _, _, _, times), rest) =>
        if id = wanted then
            Some_vt(times)
        else
            nodes_times(rest, wanted)

fun nodes_none_in{n:nat} .<n>. (xs: !Nodes(n), dir: NodeId):<1> bool =
    case+ xs of
    | NodesNil() => true
    | NodesCons(NodeOf(_, parent, _, _, _, _), rest) =>
        if parent = dir then
            false
        else
            nodes_none_in(rest, dir)

implement tree_bytes(t, id) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_bytes(nodes, id)
end

implement tree_times(t, id) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_times(nodes, id)
end

implement tree_is(t, id) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_is(nodes, id)
end

implement tree_in(t, dir, name) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_in(nodes, dir, name)
end

implement tree_is_empty(t, dir) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_none_in(nodes, dir)
end

(* ---- Paths --------------------------------------------------------------------- *)

(* One part of a path, asked in the directory at. *)
fn part_in{n:nat}(nodes: !Nodes(n), at: NodeId, name: !Buf):<1> NodeId =
    case+ nodes_is(nodes, at) of
    | IsNothing() => NO_NODE
    | IsFile() => NO_NODE
    | IsLink() => NO_NODE
    | IsDir() =>
        if is_one_dot(name) then
            at
        else if is_two_dots(name) then (
            if at = ROOT_NODE then
                at
            else
                nodes_above(nodes, at)
        ) else
            nodes_in(nodes, at, name)

(* Where the path a link holds starts, for a link in the directory at. *)
fn link_start(target: !Buf, at: NodeId):<> NodeId =
    if buf_byte_is(target, 0, SLASH) then
        ROOT_NODE
    else
        at

(* The path a link holds, and after it what was left of the path the link was met in. *)
fn link_path{n:nat}(nodes: !Nodes(n), link: NodeId, rest: !Buf, from: Sz):<1> Buf =
    case+ nodes_bytes(nodes, link) of
    | ~None_vt() => need_path("")
    | ~Some_vt(target) => let
            var whole: Buf = target
            val after = buf_part(rest, from, buf_len(rest))
            val () = buf_pushed(whole, after)
            val () = buf_free(after)
        in
            whole
        end

(* Whether a part of a path is only passed through: more comes after it. *)
datatype PartIs =
    | PartLast
    | PartInside

(* What the walk does with the entry it met. *)
datatype Passing =
    | PassOn
    | PassNot
    | PassLink

fn passes{n:nat}(nodes: !Nodes(n), met: NodeId, inside: PartIs, last: LastLink):<1> Passing =
    case+ nodes_is(nodes, met) of
    | IsNothing() => PassNot()
    | IsDir() => PassOn()
    | IsFile() => (
            case+ inside of
            | PartInside() => PassNot()
            | PartLast() => PassOn()
        )
    | IsLink() =>
        case+ inside of
        | PartInside() => PassLink()
        | PartLast() =>
            case+ last of
            | LinkFollowed() => PassLink()
            | LinkItself() => PassOn()

(* From the directory at along the bytes of path from from on. *)
fun walked{n,b:nat} .<b>. (
    left: Budget(b),
    nodes: !Nodes(n),
    at: NodeId,
    path: Buf,
    from: Sz,
    last: LastLink
):<1> NodeId =
    case+ budget_check(left) of
    | BudgetExhausted() => let
            val () = buf_free(path)
        in
            NO_NODE
        end
    | BudgetLeft() => let
            val size = buf_len(path)
        in
            if from >= size then let
                val () = buf_free(path)
            in
                at
            end else if buf_byte_is(path, from, SLASH) then
                walked(budget_spend(left), nodes, at, path, from + 1, last)
            else let
                val cut = buf_find_byte(path, from, size, SLASH)
                val stop = (if cut >= 0 then cut else size): Sz
                val name = buf_part(path, from, stop)
                val met = part_in(nodes, at, name)
                val () = buf_free(name)
                val inside = (if stop < size then PartInside() else PartLast()): PartIs
            in
                case+ passes(nodes, met, inside, last) of
                | PassOn() => walked(budget_spend(left), nodes, met, path, stop, last)
                | PassNot() => let
                        val () = buf_free(path)
                    in
                        NO_NODE
                    end
                | PassLink() => let
                        val whole = link_path(nodes, met, path, stop)
                        val () = buf_free(path)
                        val start = link_start(whole, at)
                    in
                        walked(budget_spend(left), nodes, start, whole, 0, last)
                    end
            end
        end

implement tree_at(t, path, last) = let
    val+ TreeOf(nodes, _, _) = t
    val whole = need_path(path)
in
    if buf_len(whole) = 0 then let
        val () = buf_free(whole)
    in
        NO_NODE
    end else
        walked(budget_make(PATH_STEPS), nodes, ROOT_NODE, whole, 0, last)
end

(* The end of path without the slashes it ends with. *)
fun slashes_cut{n:nat} .<n>. (path: !Buf, n: int(n)):<1> [r:nat | r <= n] int(r) =
    if n = 0 then
        0
    else if buf_byte_is(path, n - 1, SLASH) then
        slashes_cut(path, n - 1)
    else
        n

(* What stands before the last '/' of the first stop bytes; a path without one lies in the root. *)
fn dir_part(path: !Buf, cut: [c:int | c >= ~1; c < SZ_MAX] int(c)):<1> Buf =
    if cut > 0 then
        buf_part(path, 0, cut)
    else
        need_path("/")

(* Whether name can be that of an entry. *)
fn is_name(name: !Buf):<> bool =
    if buf_len(name) = 0 then
        false
    else if buf_len(name) > NODE_NAME_MAX then
        false
    else if is_one_dot(name) then
        false
    else
        not(is_two_dots(name))

fn dir_or_none(t: !Tree, path: string):<1> NodeId = let
    val id = tree_at(t, path, LinkFollowed())
in
    case+ tree_is(t, id) of
    | IsDir() => id
    | IsFile() => NO_NODE
    | IsLink() => NO_NODE
    | IsNothing() => NO_NODE
end

implement tree_place(t, path) = let
    val whole = need_path(path)
    val stop = slashes_cut(whole, buf_len(whole))
    val cut = buf_rfind_byte(whole, 0, stop, SLASH)
    val name = buf_part(whole, cut + 1, stop)
    val above = dir_part(whole, cut)
    val dir = (
        if is_name(name) then
            dir_or_none(t, buf_cstr(above))
        else
            NO_NODE
    ): NodeId
    val () = buf_free(above)
    val () = buf_free(whole)
in
    @(dir, name)
end

(* "/" and the name of the entry wanted before tail. *)
fun nodes_named{n:nat} .<n>. (xs: !Nodes(n), wanted: NodeId, tail: Buf):<1> Buf =
    case+ xs of
    | NodesNil() => tail
    | NodesCons(NodeOf(id, _, name, _, _, _), rest) =>
        if id <> wanted then
            nodes_named(rest, wanted, tail)
        else let
            var whole: Buf = need_path("/")
            val () = buf_pushed(whole, name)
            val () = buf_pushed(whole, tail)
            val () = buf_free(tail)
        in
            whole
        end

fun nodes_path{n,b:nat} .<b>. (left: Budget(b), nodes: !Nodes(n), id: NodeId, tail: Buf):<1> Buf =
    case+ budget_check(left) of
    | BudgetExhausted() => tail
    | BudgetLeft() =>
        if id <= ROOT_NODE then
            tail
        else let
            val longer = nodes_named(nodes, id, tail)
        in
            nodes_path(budget_spend(left), nodes, nodes_above(nodes, id), longer)
        end

implement tree_path(t, id) = let
    val+ TreeOf(nodes, _, _) = t
    val path = nodes_path(budget_make(PATH_STEPS), nodes, id, need_path(""))
    val () = buf_terminate(path)
in
    path
end

fun nodes_below{n,b:nat} .<b>. (
    left: Budget(b),
    nodes: !Nodes(n),
    id: NodeId,
    above: NodeId
):<1> bool =
    case+ budget_check(left) of
    | BudgetExhausted() => false
    | BudgetLeft() =>
        if id = above then
            true
        else if id <= ROOT_NODE then
            false
        else
            nodes_below(budget_spend(left), nodes, nodes_above(nodes, id), above)

implement tree_is_below(t, id, above) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_below(budget_make(PATH_STEPS), nodes, id, above)
end

(* ---- Changes ------------------------------------------------------------------- *)

(* The entry wanted, taken out of the table. *)
fun node_out{n:nat} .<n>. (
    xs: &Nodes(n) >> Nodes(m),
    wanted: NodeId
):<1> #[m:nat | m <= n; m + 1 >= n] Option_vt(Node) =
    case+ xs of
    | NodesNil() => None_vt()
    | @NodesCons(node, rest) => let
            val+ NodeOf(id, _, _, _, _, _) = node
        in
            if id = wanted then let
                val found = node
                val others = rest
                val () = free@{0}(xs)
                val () = xs := others
            in
                Some_vt(found)
            end else let
                val found = node_out(rest, wanted)
                prval () = fold@(xs)
            in
                found
            end
        end

implement tree_add(t, dir, name, kind, bytes) = let
    val+ @TreeOf(nodes, next, clock) = t
    val id = next
    val () = clock := next_of(clock)
    val times: NodeTimes = @{modified = clock, born = clock, kept = NEVER_KEPT}
    val () = nodes := NodesCons(NodeOf(id, dir, name, kind, bytes, times), nodes)
    val () = next := next_of(next)
    prval () = fold@(t)
in
    id
end

implement tree_drop(t, id) = let
    val+ @TreeOf(nodes, _, clock) = t
    val () = clock := next_of(clock)
    val found = node_out(nodes, id)
    prval () = fold@(t)
in
    case+ found of
    | ~None_vt() => ()
    | ~Some_vt(~NodeOf(_, _, name, _, bytes, _)) => let
            val () = buf_free(name)
        in
            buf_free(bytes)
        end
end

(* The table with the entry that was taken out, in dir under name. *)
fn node_moved{n:nat}(
    nodes: Nodes(n),
    found: Option_vt(Node),
    dir: NodeId,
    name: Buf
):<1> [m:nat] Nodes(m) =
    case+ found of
    | ~None_vt() => let
            val () = buf_free(name)
        in
            nodes
        end
    | ~Some_vt(~NodeOf(id, _, old, kind, bytes, times)) => let
            val () = buf_free(old)
        in
            NodesCons(NodeOf(id, dir, name, kind, bytes, times), nodes)
        end

implement tree_move(t, id, dir, name) = let
    val+ @TreeOf(nodes, _, clock) = t
    val () = clock := next_of(clock)
    val found = node_out(nodes, id)
    val () = nodes := node_moved(nodes, found, dir, name)
    prval () = fold@(t)
in
end

(* The same with other contents, written at now. *)
fn node_rewritten{n:nat}(
    nodes: Nodes(n),
    found: Option_vt(Node),
    bytes: Buf,
    now: Sz
):<1> [m:nat] Nodes(m) =
    case+ found of
    | ~None_vt() => let
            val () = buf_free(bytes)
        in
            nodes
        end
    | ~Some_vt(~NodeOf(id, dir, name, kind, old, times)) => let
            val () = buf_free(old)
            val times: NodeTimes = @{modified = now, born = times.born, kept = times.kept}
        in
            NodesCons(NodeOf(id, dir, name, kind, bytes, times), nodes)
        end

implement tree_rewrite(t, id, bytes) = let
    val+ @TreeOf(nodes, _, clock) = t
    val () = clock := next_of(clock)
    val found = node_out(nodes, id)
    val () = nodes := node_rewritten(nodes, found, bytes, clock)
    prval () = fold@(t)
in
end

(* The same with a creation time kept. *)
fn node_kept{n:nat}(nodes: Nodes(n), found: Option_vt(Node), kept: KeptTime):<1> [m:nat] Nodes(m) =
    case+ found of
    | ~None_vt() => nodes
    | ~Some_vt(~NodeOf(id, dir, name, kind, bytes, times)) => let
            val times: NodeTimes = @{modified = times.modified, born = times.born, kept = kept}
        in
            NodesCons(NodeOf(id, dir, name, kind, bytes, times), nodes)
        end

implement tree_keep(t, id, seconds, nanoseconds) = let
    val+ @TreeOf(nodes, _, _) = t
    val kept: KeptTime = @{is_kept = true, seconds = seconds, nanoseconds = nanoseconds}
    val found = node_out(nodes, id)
    val () = nodes := node_kept(nodes, found, kept)
    prval () = fold@(t)
in
end

(* ---- Listings ------------------------------------------------------------------ *)

fun names_reverse{a,b:nat} .<a>. (xs: Names(a), done: Names(b)):<1> Names(a + b) =
    case+ xs of
    | ~NamesNil() => done
    | ~NamesCons(name, kind, rest) => names_reverse(rest, NamesCons(name, kind, done))

fun nodes_names{n,k:nat} .<n>. (xs: !Nodes(n), dir: NodeId, names: Names(k)):<1> [m:nat] Names(m) =
    case+ xs of
    | NodesNil() => names_reverse(names, NamesNil())
    | NodesCons(NodeOf(_, parent, name, kind, _, _), rest) =>
        if parent = dir then
            nodes_names(rest, dir, NamesCons(need_path_of(name), kind, names))
        else
            nodes_names(rest, dir, names)

implement tree_names(t, dir) = let
    val+ TreeOf(nodes, _, _) = t
in
    nodes_names(nodes, dir, NamesNil())
end

implement names_free(xs) = let
    fun walk{n:nat} .<n>. (xs: Names(n)):<1> void =
        case+ xs of
        | ~NamesNil() => ()
        | ~NamesCons(name, _, rest) => let
                val () = buf_free(name)
            in
                walk(rest)
            end
in
    walk(xs)
end

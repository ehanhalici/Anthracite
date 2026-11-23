(* Nodes are visited in order from cursor: i walks toward n, so n - i is the
   metric. The cursor ends at the first node that was not consumed. *)
fun find_line_owner_node_scan{nD1,tD1:nat} {i,n:int | i <= n} .<n-i>. (
  d: !DocOf(nD1, tD1), line: int, cursor: &int >> _, i: int(i), n: int(n), best_i: int, best_r: int
): int =
  if i >= n then let val () = cursor := i in best_i end
  else let
    val () = performance_note(PERF_FOLD_NODE_VISITS, 1)
    val st = doc_node_start(d, i)
    val l = doc_line_of(d, st)
  in
    if igt(l, line) then let val () = cursor := i in best_i end else let
      val rank = if ieq(l, line) then node_block_rank(doc_node_kind(d, i)) else 0
      val better = igt(rank, best_r)
    in
      find_line_owner_node_scan(d, line, cursor, i + 1, n,
        if better then i else best_i, if better then rank else best_r)
    end
  end

fun find_line_owner_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), line: int, cursor: &int >> _, nn: int, best_i: int, best_r: int): int = let
  val [i:int] i = airlock_int(cursor)
  val [n:int] n = airlock_int(nn)
in
  if i <= n then find_line_owner_node_scan(d, line, cursor, i, n, best_i, best_r) else best_i
end

fun stamp_one_region_node{nD1,tD1:nat}(d: !DocOf(nD1, tD1), off: int, ni: int, nn: int): void =
  if ige(ni, 0) andalso ilt(ni, nn) then let
    val fl = doc_node_flags(d, ni)
    val new_fl = (if ieq(iand(fl, FL_FOLDABLE), 0) then iadd(fl, FL_FOLDABLE) else fl)
    val () = node_field_set(d, ni, NF_FLAGS, new_fl)
    val coll = (if fold_has(d, off) then 1 else 0) : int
    val () = node_field_set(d, ni, NF_COLLAPSED, coll)
  in
  end else ()
fun stamp_regions_with_fuel{nD1,tD1:nat} {remaining:nat} .<remaining>. (
  remaining: int(remaining), d: !DocOf(nD1, tD1), r: int, nn: int, cursor: &int >> _, last_line: int, last_node: int
): void =
  if remaining > 0 then (
    case+ doc_region_row(d, r) of
    | ~Some_vt(row) => let
        val owner = row.owner
        val node = if ieq(owner, last_line) then last_node else
          find_line_owner_node(d, owner, cursor, nn, ~1, 0)
        val () = stamp_one_region_node(d, row.offset, node, nn)
      in stamp_regions_with_fuel(remaining-1, d, iadd(r, 1), nn, cursor, owner, node) end
    | ~None_vt() => ()
  ) else ()

fun sync_one_node_hidden{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int): void = let
  val st = doc_node_start(d, i)
  val line = doc_line_of(d, st)
  val hid = doc_is_line_hidden(d, line)
in
  if ieq(hid, 1) then let
    val () = doc_node_set_hidden(d, i, On)
    val () = doc_node_set_height(d, i, 0)
  in
  end else
    doc_node_set_hidden(d, i, Off)
end

fun sync_nodes_hidden_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, n: int): void =
  if left = 0 then () else (
    if i >= n then ()
    else let
      val () = sync_one_node_hidden(d, i)
    in
      sync_nodes_hidden_left(left - 1, d, iadd(i, 1), n)
    end
  )

implement doc_compute_foldability(d) = let
  val () = performance_note(PERF_FOLD_PREPARES, 1)
  var r = doc_take_regions(d)
  var h = doc_take_hidden(d)
  val nreg = fold_region_build(d, r)
  val () = fold_regions_compute_hidden(d, r, h)
  val () = doc_put_regions(d, r)
  val () = doc_put_hidden(d, h)
  val nn = d_nnodes(d)
  var cursor: int = 0
  val () = clear_flags_left(airlock_nat(imax(0, isub(nn, 0))), d, 0, nn)
  val () = stamp_regions_with_fuel(airlock_nat(imax(0, nreg)), d, 0, nn, cursor, ~1, ~1)
  val () = sync_nodes_hidden_left(airlock_nat(imax(0, isub(nn, 0))), d, 0, nn)
in
end

fun fold_apply{nD1,tD1:nat}(d: !DocOf(nD1, tD1)): void = doc_compute_foldability(d)

fun node_height{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, lh: int): int = let
  val k = doc_node_kind(d, i)
  val lines = count_nl(d, doc_node_start(d, i), doc_node_end(d, i), 1)
in
  if is_on(doc_node_hidden(d, i)) then 0
  else if is_kind(k, KMathb) then imax(doc_math_block_height(lh), doc_node_height(d, i))
  else if is_kind(k, KEmbed) then let
    val a = doc_node_height(d, i)
  in
    if igt(a, 8) then a else 0
  end
  else if is_inline(k) then 0
  else if is_kind(k, KHr) then 12
  else if is_kind(k, KImage) then let
    val a = doc_node_height(d, i)
  in
    if igt(a, 8) then a else 96
  end
  else imul(lines, lh)
end

fun apply_one_node_vis{nD1,tD1:nat}(d: !DocOf(nD1, tD1), i: int, lh: int): void = let
  val st = doc_node_start(d, i)
  val line = doc_line_of(d, st)
  val hid = doc_is_line_hidden(d, line)
in
  if ieq(hid, 1) then let
    val () = doc_node_set_hidden(d, i, On)
    val () = doc_node_set_height(d, i, 0)
  in
  end else let
    val () = doc_node_set_hidden(d, i, Off)
    val h = node_height(d, i, lh)
    val () = doc_node_set_height(d, i, h)
  in
  end
end

fun apply_nodes_vis_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), i: int, n: int, lh: int): void =
  if left = 0 then () else (
    if i >= n then ()
    else let
      val () = apply_one_node_vis(d, i, lh)
    in
      apply_nodes_vis_left(left - 1, d, iadd(i, 1), n, lh)
    end
  )

implement doc_layout_ast_prepare(d, line_height) = let
  val () = doc_compute_foldability(d)
  val nodes = d_nnodes(d)
in
  apply_nodes_vis_left(airlock_nat(imax(0, isub(nodes, 0))), d, 0, nodes, line_height)
end

implement doc_layout_line_hidden(d, start, stop, node_count) = let
  val line = doc_line_of(d, start)
in
  doc_is_line_hidden(d, line)
end

fun widget_h_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), st: int, en: int, i: int, n: int, acc: int): int =
  if left = 0 then acc else (
    if ige(i, n) then acc
    else let
      val k = doc_node_kind(d, i)
      val ns = doc_node_start(d, i)
      val h = doc_node_height(d, i)
      val is_widget = is_kind(k, KImage) orelse is_kind(k, KEmbed) orelse is_kind(k, KMathb)
      val wh = if is_kind(k, KMathb) andalso ieq(h, 0) then 24 else h
      val use = if is_off(doc_node_hidden(d, i)) andalso ige(ns, st) andalso ilt(ns, en) andalso is_widget andalso igt(wh, acc) then wh else acc
    in
      widget_h_left(left - 1, d, st, en, iadd(i, 1), n, use)
    end
  )

fun widget_h{nD1,tD1:nat}(d: !DocOf(nD1, tD1), st: int, en: int, i: int, n: int, acc: int): int = widget_h_left(airlock_nat(imax(0, isub(n, i))), d, st, en, i, n, acc)

implement doc_layout_widget_height(d, start, stop, node_count) =
  widget_h(d, start, stop, 0, node_count, 0)

fun line_heading_extra(k: NodeKind, lh: int): int =
  if is_kind(k, KH1) then iadd(idiv(imul(lh, 3), 4), 24)
  else if is_kind(k, KH2) then iadd(idiv(lh, 2), 18)
  else if is_kind(k, KH3) then iadd(idiv(lh, 4), 14)
  else if is_kind(k, KH4) then 12
  else if is_kind(k, KH5) then 8
  else 0

fun line_heading_pad_left{nD1,tD1:nat} {k:nat} .<k>. (left: int(k), d: !DocOf(nD1, tD1), st: int, en: int, i: int, n: int, lh: int, acc: int): int =
  if left = 0 then acc else (
    if ige(i, n) then acc
    else let
      val k = doc_node_kind(d, i)
      val ns = doc_node_start(d, i)
      val ex = if ige(ns, st) andalso ilt(ns, en) then line_heading_extra(k, lh) else 0
    in
      line_heading_pad_left(left - 1, d, st, en, iadd(i, 1), n, lh, imax(acc, ex))
    end
  )

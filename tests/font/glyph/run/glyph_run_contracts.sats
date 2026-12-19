staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"

fun run_test_updated(status: GlyphEditStatus): bool
fun run_test_rejected(status: GlyphEditStatus): bool
fun run_test_unchanged(status: GlyphEditStatus): bool
fun run_test_take{phase:int}(
    edit: GlyphRunEdit(phase),
    expected: (GlyphEditStatus) -<fun1> bool,
    errors: &Nat >> _
): GlyphRun(phase)
fun run_test_nominal{c:nat}(capacity: int(c), count: int, errors: &Nat >> _): GlyphRun(0)
fun run_test_indices(a: int, b: int): [n:nat] BufN(n)
fun run_test_outputs(a: int, b: int): BufN(8)
fun run_test_nodes(a: int, b: int): BufN(8)
fun run_test_basic(): [ne:nat] int(ne)
fun run_test_ligatures(): [ne:nat] int(ne)
fun run_test_positions(): [ne:nat] int(ne)
fun run_test_stress(): [ne:nat] int(ne)

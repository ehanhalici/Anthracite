staload "mem.sats"
staload "data_font/glyph/run/glyph_run_types.sats"
staload "data_font/glyph/pass/glyph_pass_types.sats"
staload "data_font/opentype/reverse_lookup/ot_reverse_lookup_types.sats"
staload "font/opentype/lookup_holder/ot_reverse_lookup_holder.sats"

fun reverse_pass_parse(b: !Buf): OtReverseLookup
fun reverse_pass_ready(s: GlyphPassStatus): bool
fun reverse_pass_table(): Buf
fun reverse_pass_run(count: int, errors: &Nat >> _): GlyphRun(1)
fun reverse_pass_basic(): [ne:nat] int(ne)
fun reverse_pass_cache(): [ne:nat] int(ne)
fun reverse_pass_rollback(): [ne:nat] int(ne)
fun reverse_pass_masks(): [ne:nat] int(ne)
fun reverse_pass_stress(): [ne:nat] int(ne)

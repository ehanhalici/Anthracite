staload "mem.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/substitution/gsub_reverse_types.sats"

fun gsub_reverse_coverages{b,l:nat}{nb:nat}(
    font: !BufN(nb),
    info: GsubReverseInfoOf(nb, b, l)
):<1> GsubReverseBoundRead(nb)
fun gsub_reverse_fields{m,b,l:nat}(info: GsubReverseInfoOf(m, b, l)):<1> Buf

staload "data_text/unicode/unicode_property.sats"
staload "data_text/unicode/unicode_db.sats"

fun line_contract_units(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    db: !UnicodeDb
): [ne:nat] int(ne)
fun line_contract_stress(
    map: !PropertyMap(4),
    width: !PropertyMap(5),
    category: !PropertyMap(6),
    db: !UnicodeDb
): [ne:nat] int(ne)

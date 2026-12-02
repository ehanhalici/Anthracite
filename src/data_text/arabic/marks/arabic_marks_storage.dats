#include "data_text/arabic/marks/arabic_marks_internal.hats"

implement arabic_mark_unit(source, index) =
    @{
        scalar = scalar_value_at(source, index),
        start = scalar_start_at(source, index),
        finish = scalar_end_at(source, index)
    }

implement arabic_mark_store(source, index, unit) =
    scalar_put_at(source, index, unit.scalar, unit.start, unit.finish)

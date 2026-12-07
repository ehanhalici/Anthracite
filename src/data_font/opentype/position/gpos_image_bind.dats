#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
staload "mem.sats"
staload "data_font/opentype/position/gpos_image_bind.sats"

implement gpos_image_fits(b, m) = m <= bufn_capacity(b)

implement gpos_image_refused() =
    println!("event=position_lookup status=rejected reason=image_shorter_than_lookup")

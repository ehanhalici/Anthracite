#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "data_ast/document/doc.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "mem.sats"
staload "effect/need.sats"

implement embedded_source_equal(a, b) = source_stamp_same(a, b)

implement embedded_source_absent() =
    @{
        exists = false,
        seconds = 0LL,
        nanoseconds = 0,
        length = 0LL,
        device = 0ULL,
        inode = 0ULL,
        shadow = false
    }

implement embedded_doc_load(d, path, level, note) = let
    val () = doc_set_embed_level(d, level)
in
    doc_load_read(d, path, note)
end

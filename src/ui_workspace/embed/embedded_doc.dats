#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"
#include "foundation/arith_strict.hats"

staload "data_ast/document/doc.sats"
staload "ui_workspace/embed/embedded_doc.sats"
staload "mem.sats"
staload "effect/need.sats"
staload "core_runtime/document_log.sats"

implement embedded_source_equal(a, b) = source_stamp_same(a, b)

implement embedded_source_absent() =
    @{
        exists = false,
        seconds = 0L,
        nanoseconds = 0,
        length = 0L,
        device = 0ULL,
        inode = 0ULL,
        shadow = false
    }

implement embedded_doc_load(d, path, level, note) = let
    val () = doc_set_embed_level(d, level)
    val load = doc_load_read(d, path, note)
    val loaded = doc_load_log(path, load)
    val () = doc_load_free(load)
in
    loaded
end

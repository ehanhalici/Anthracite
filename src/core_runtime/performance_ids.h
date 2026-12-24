#ifndef ANTH_PERFORMANCE_IDS_H
#define ANTH_PERFORMANCE_IDS_H
#define PERF_DOCUMENT_LOADS 0
#define PERF_AST_PARSES 1
#define PERF_FOLD_PREPARES 2
#define PERF_LAYOUT_BUILDS 3
#define PERF_WRAP_BUILDS 4
#define PERF_WIDTH_QUERIES 5
#define PERF_SHAPE_CALLS 6
#define PERF_SHAPED_BYTES 7
#define PERF_READ_BYTES 8
#define PERF_PAINT_ROWS 9
#define PERF_EMBED_HITS 10
#define PERF_EMBED_MISSES 11
#define PERF_VISUAL_INDEX_BUILDS 12
#define PERF_FOLD_NODE_VISITS 13
#define PERF_MEDIA_INDEX_BUILDS 14
#define PERF_GL_FLUSH_CALLS 15
#define PERF_GL_MODE_SWITCHES 16
#define PERF_GL_QUADS 17
#define PERF_FONT_ATLAS_UPLOADS 18
#define PERF_ALLOC_CALLS 19
#define PERF_ALLOC_BYTES 20
#define PERF_WRAP_LINES 21
#define PERF_LAYOUT_UPDATES 22
/* Every ATS allocation (boxes, arrays, buffers) through the arena hooks; alloc_calls counts Buf payloads and typed arrays. */
#define PERF_HEAP_ALLOCS 23
/* The heap allocations made by the shaping calls (font_span_make / font_span_from_analysis);
   counted only in a build with ANTHRACITE_PHASE_PROBE, 0 elsewhere. */
#define PERF_SHAPE_HEAP_ALLOCS 24
/* File system calls, counted by the os backends: read() calls on files (read_bytes is their sum),
   atomic writes and file copies (each ends with one fsync), the bytes of the atomic writes, and
   metadata calls (stat, access, getxattr, opendir; not each readdir). */
#define PERF_FILE_READS 25
#define PERF_FILE_WRITES 26
#define PERF_WRITE_BYTES 27
#define PERF_FS_METADATA 28
#define PERF_COUNTER_COUNT 29

#define PERF_PHASE_FRAME_TOTAL 0
#define PERF_PHASE_EVENT_DISPATCH 1
#define PERF_PHASE_APP_DRAW 2
#define PERF_PHASE_DRAW_PANES 3
#define PERF_PHASE_VISUAL_PREPARE 4
#define PERF_PHASE_DOC_LAYOUT 5
#define PERF_PHASE_VISUAL_PAINT 6
#define PERF_PHASE_REND_FLUSH 7
#define PERF_PHASE_PLAT_SWAP 8
#define PERF_PHASE_DRAW_SIDEBAR 9
#define PERF_PHASE_DRAW_OVERLAYS 10
#define PERF_PHASE_AST_REPARSE 11
#define PERF_PHASE_FONT_GLYPH 12
#define PERF_PHASE_COUNT 13
#endif

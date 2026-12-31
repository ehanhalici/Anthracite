#define ATS_DYNLOADFLAG 0
#include "share/atspre_define.hats"
#include "share/atspre_staload.hats"
#include "common.hats"

(* Initial allocation policy; capacities are measured in bytes. *)
macdef FONT_OPEN_FILE_INITIAL_BYTES = 1
macdef FONT_OPEN_BUFFER_INITIAL_BYTES = 8192

staload "mem.sats"
#include "mem_array.hats"
staload "airlock.sats"
#include "foundation/arith_strict.hats"
staload "flag.sats"
staload "os/cstr.sats"
staload "gfx/gfx.sats"
staload "data_font/resources/font.sats"
staload "data_font/resources/face_id.sats"
staload "foundation/pixel.sats"
staload "foundation/screen_fit.sats"
staload "foundation/work_tally.sats"
staload "data_font/resources/font_owner.sats"
staload "data_font/sfnt/sfnt.sats"
staload "data_font/raster/font_gray.sats"
staload "data_font/raster/font_decompose.sats"
staload "data_font/glyph/core/glyph_component.sats"
staload "data_text/source/text_source.sats"
staload "data_font/atlas/font_glyph_id.sats"
staload "data_font/native/shape/native_shape_types.sats"
staload "data_font/native/ownership/font_native_types.sats"
staload "data_font/native/ownership/font_native.sats"
staload "data_font/private/font_native_owner.sats"
staload "data_font/native/text/native_text_assets_types.sats"
staload "data_font/native/text/native_text_analysis_types.sats"
staload "data_font/native/text/native_text_context_types.sats"
staload "data_font/native/text/native_text_items_types.sats"
staload "data_font/opentype/tables/opentype_types.sats"
staload "data_font/opentype/tables/opentype_reader.sats"
staload "data_font/opentype/shape/ot_shape_types.sats"
staload "data_font/text/font_text_types.sats"
staload "data_font/text/font_text.sats"
staload "data_font/private/font_text_owner.sats"
staload "data_font/resources/font_registry.sats"
staload "data_font/private/font_storage.sats"

#define FONT_ATLAS_WIDTH_PIXELS 1024
#define FONT_ATLAS_HEIGHT_PIXELS 1024
#define FONT_ATLAS_BYTES 1048576
#define FONT_MAX_POINTS 3000
#define FONT_OUTLINE_INITIAL_POINTS 3200
(* Fixed-capacity work tables of the Font owner: capacity is a static index (BufN), so
   every access below is an index proven against it (words: 4 bytes each). *)
#define FONT_FLAG_BYTES 8192
#define FONT_CACHE_ROWS 1024
#define FONT_CFF_STACK_WORDS 80

(* A style face of the primary face: its bytes, tables, glyph locations and CFF context, the
   parts a swap trades with the primary's (no character map: the glyph id is the primary's). *)
datavtype StyleFace_ =
    STYLE_FACE of @{file = Buf, info = SfntMetadata, loca = SfntLoca, cff_ctx = SfntCffContext}

datavtype Font_ =
    FONT of @{
        file = Buf,
        dir = SfntCharMap,
        fb_dir = SfntCharMap,
        sy_dir = SfntCharMap,
        em_dir = SfntCharMap,
        fb_file = Option_vt(Buf),
        sy_file = Option_vt(Buf),
        em_file = Option_vt(Buf),
        strong_face = Option_vt(StyleFace_),
        italic_face = Option_vt(StyleFace_),
        light_face = Option_vt(StyleFace_),
        info = SfntMetadata,
        fb_info = SfntMetadata,
        sy_info = SfntMetadata,
        em_info = SfntMetadata,
        loca = SfntLoca,
        fb_loca = SfntLoca,
        sy_loca = SfntLoca,
        em_loca = SfntLoca,
        atlas = BufN(FONT_ATLAS_BYTES),
        cache = [l:addr] arrayptr(GlyphCacheRow, l, FONT_CACHE_ROWS),
        xs = OutlineAxis,
        ys = OutlineAxis,
        fl = BufN(FONT_FLAG_BYTES),
        ends = OutlineEnds,
        (* FreeType's grey raster cells and cubic arc stack of the glyph being drawn *)
        cells = GrayCells,
        arcs = GrayArcs,
        px = FontPx,
        density = Density,
        asc = SfntMetric,
        desc = SfntMetric,
        lgap = SfntMetric,
        npts = [n:nat | n <= 3200] int(n),
        nends = [n:nat | n <= 512] int(n),
        pen_x = [n:nat | n <= 1023] int(n),
        pen_y = [n:nat | n <= 1023] int(n),
        row_h = [n:nat | n <= 254] int(n),
        aw = int(FONT_ATLAS_SIDE),
        ah = int(FONT_ATLAS_SIDE),
        (* the atlas as a texture, none until a glyph is drawn; and one out of date, which the next
           ensure_tex frees *)
        tex = Tex,
        old_tex = Tex,
        has_ttf = Toggle,
        line_h = PxNat,
        asc_px = PxNat,
        fb_has = Toggle,
        sy_has = Toggle,
        em_has = Toggle,
        native_primary = Option_vt(NativeShapeCache),
        native_fallback = Option_vt(NativeShapeCache),
        native_symbol = Option_vt(NativeShapeCache),
        native_emoji = Option_vt(NativeShapeCache),
        native_generation = Nat,
        native_fb_generation = Nat,
        native_sy_generation = Nat,
        native_em_generation = Nat,
        cff_ctx = SfntCffContext,
        fb_cff_ctx = SfntCffContext,
        sy_cff_ctx = SfntCffContext,
        em_cff_ctx = SfntCffContext,
        cff_stk = [l:addr] arrayptr(Cff16, l, FONT_CFF_STACK_WORDS),
        text_session = Option_vt(FontTextSession),
        registry = [n:pos] int(n)
        (* Face files this Font was loaded from, so another thread can open the same faces. *)
        ,
        source_id = [n:nat] int(n),
        primary_path = Buf,
        fallback_path = Buf,
        (* the work counted on this Font's thread, until the shell publishes it *)
        tally = WorkTally,
        (* the reports of the same work, newest first *)
        reports = WorkReports
    }

(* skill.md 1. kural istisnasi: ATS2 soyut tip gerceklemesi (sats'taki absviewtype). Kanit disi cast veya ham C yoktur. *)
assume Font = Font_

(* Font resource ownership and private storage access. *)
#include "foundation/quotient.hats"

(* Private implementation groups share this owner and its linear representation. *)
#include "data_font/resources/private/font/ztex.hats"
#include "data_font/resources/private/font/font_atlas_w.hats"
#include "data_font/resources/private/font/pt_x.hats"
#include "data_font/resources/private/font/font_sources.hats"

(* Stable numeric node IDs and source byte spans. Dead nodes never relocate
   their neighbours; the three native columns hold flat, allocation-free rows. *)
staload "foundation/arith.sats"
staload "data_font/opentype/definition/gdef_types.sats"
staload "data_font/resources/face_id.sats"

(* Size caps for hostile font input. They bound allocations and sums so the signed int arithmetic of the callers
   cannot overflow; they are not recursion fuel and never feed a decreasing metric. All equal 2^28. *)
macdef GLYPH_STORAGE_BYTES_LIMIT = 268435456 (* total bytes of one storage's three column sets *)
macdef GLYPH_COMPONENT_LIMIT = 268435456 (* sum of ligature components a node may accumulate *)

stadef GLYPH_COMPONENT_MAX =
    268435456 (* the same limit as a static: a component count is at most it *)
typedef GlyphComponents = [c:nat | c <= GLYPH_COMPONENT_MAX] int(c)

macdef GLYPH_RUN_OUTPUT_LIMIT = 268435456 (* glyph ids one multiple substitution may emit *)

stadef GLYPH_RUN_OUTPUT_MAX =
    268435456 (* the same limit as a static, for the proof 4 * count fits an int *)

macdef GLYPH_ALLOCATION_BYTES_LIMIT =
    268435456 (* bytes of auxiliary tables (stacks, windows, arenas, lookup maps) one pass may allocate *)
(* Work budget, not a recursion metric: the number of lookup/walk steps one lookup may spend on hostile font input
   before it is rejected as GlyphPassCapacity / PositionCapacity (tests rely on the rejection). Loops that spend it
   carry their own metric (the remaining count itself or the list length). *)
macdef GLYPH_WORK_BUDGET = 268435456

datatype GlyphSourceProperties =
      GlyphSourceRaw
    | GlyphSourceUnicode

datatype GlyphRunPhase(int) =
      RunNominal(0)
    | RunSubstitution(1)
    | RunPositioning(2)
    | RunFrozen(3)

datatype GlyphLife =
      GlyphVacant
    | GlyphLive
    | GlyphRemoved

datatype GlyphAssociation =
      Unassociated
    | LigatureOwner
    | LigatureMark
    | LigatureForward

datatype GlyphAttachment =
      AttachmentNone
    | AttachmentMark
    | AttachmentCursive

(* A glyph id is a uint16 (the font's glyph ids never exceed 65535), by every producer of the run. *)
typedef GlyphCore = @{
    glyph = natLte(65535),
    scalar = Nat,
    sourceStart = Nat,
    sourceEnd = Nat,
    cluster = Nat,
    mask = uint,
    association = GlyphAssociation,
    ligature = Nat,
    component = GlyphComponents,
    components = GlyphComponents,
    multiplied = bool,
    unicodeKind = GdefGlyphKind,
    ignorable = bool
}

(* A list link read out of a run: a node id, or -1 for "no neighbour" (end of the list). Nothing below -1 exists. *)
typedef GlyphLinkId = [j:int | j >= ~1] int(j)

typedef GlyphLinks = @{
    life = GlyphLife,
    previous = GlyphLinkId,
    next = GlyphLinkId
}

(* A coordinate of a positioned glyph in 26.6 pixels. The bound is symmetric and leaves two spare bits: a
   coordinate negates with no test, and the sum or difference of two is an int. glyph_position_checked is the
   one gate into it; a font whose coordinates leave it is refused as PositionOverflow. *)
stadef GLYPH_COORD_MAX = 536870911

macdef GLYPH_COORD_MAX_VALUE = 536870911

typedef GlyphCoord = [v:int | ~GLYPH_COORD_MAX <= v; v <= GLYPH_COORD_MAX] int(v)

(* parent is the node id of the attachment parent, or -1 when there is none; nothing below -1 exists. *)
typedef GlyphPosition = @{
    xAdvance = GlyphCoord,
    yAdvance = GlyphCoord,
    xOffset = GlyphCoord,
    yOffset = GlyphCoord,
    attachment = GlyphAttachment,
    parent = GlyphLinkId,
    anchorX = GlyphCoord,
    anchorY = GlyphCoord
}

(* sizeof<GlyphPosition>: a byte budget divides by it as a constant (the layout test compares them). *)
macdef GLYPH_POSITION_BYTES = 40

(* head and tail are node ids of the live list, or -1 while the run is empty; nothing below -1 exists. *)
typedef GlyphRunMeta = @{
    used = Sz,
    live = Sz,
    head = GlyphLinkId,
    tail = GlyphLinkId,
    font = FaceId,
    glyphs = natLte(65535),
    sourceLength = Nat,
    nextLigature = Sz,
    properties = GlyphSourceProperties
}

(* MetaRejected: a node id of an already validated table lies outside the run; the caller reports it. *)
datavtype GlyphMetaOutcome =
      MetaUpdated of GlyphRunMeta
    | MetaRejected

(* A node id proven below the storage count n. Plain int ids (links, node tables) cross into this type only
   through glyph_storage_node / glyph_run_live, which compare against n and report GlyphNodeAbsent otherwise. *)
typedef GlyphNode(n:int) = [i:nat | i < n] int(i)

(* A live node of n, or none: a flat record (no box), found => 0 <= at < n. A case on
   @{found=true,at=x} / @{found=false,at=_} proves x < n in the found branch. *)
typedef GlyphNodeRef(n:int) = [b:bool][i:int | (b && i >= 0 && i < n) || (~b && i == 0)] @{
    found = bool(b),
    at = int(i)
}

(* The same for the id i that was asked for: found => the node is i itself, so i is a node below n. The id is
   any int: node ids live as int32 words in byte columns, and this is where such a word is read as a node. *)
typedef GlyphNodeOf(n:int,i:int) = [b:bool][k:int |
    (b && k == i && k >= 0 && k < n) || (~b && k == 0)
] @{
    found = bool(b),
    at = int(k)
}

(* A stored link is a node below n or the sentinel -1; it is proven when written, so walkers never re-check its range. *)
typedef GlyphLink(n:int) = [j:int | ~1 <= j; j < n] int(j)

typedef GlyphStoredLinks(n:int) = @{
    life = GlyphLife,
    previous = GlyphLink(n),
    next = GlyphLink(n)
}

(* A link read, unboxed: @{at=true,node=i} with i < n; @{at=false,done=true} the end of the list;
   @{at=false,done=false} a broken link. Match with @{at=true,done=_,node=x} / @{at=false,done=true,node=_} /
   @{at=false,done=false,node=_}. *)
typedef GlyphLinkRef(n:int) = [a,e:bool][i:int | (a && i >= 0 && i < n) || (~a && i == 0)] @{
    at = bool(a),
    done = bool(e),
    node = int(i)
}

datavtype GlyphStorage(int) =
    {n:nat | n <= SZ_MAX}{a,b,c:addr} GlyphStorage(n) of (
        int(n),
        arrayptr(GlyphCore, a, n),
        arrayptr(GlyphStoredLinks(n), b, n),
        arrayptr(GlyphPosition, c, n)
    )

datavtype GlyphRun(phase:int) =
    {n:nat} GlyphRun(phase) of (GlyphRunPhase(phase), GlyphRunMeta, GlyphStorage(n))

datatype GlyphEditStatus =
      GlyphUpdated
    | GlyphUnchanged
    | GlyphCapacity
    | GlyphNode
    | GlyphDomain
    | GlyphSource
    | GlyphOrder
    | GlyphAssociationError
    | GlyphOverflow

datavtype GlyphRunCreated =
      GlyphRunCreated of GlyphRun(0)
    | GlyphRunRejected of GlyphEditStatus

datavtype GlyphRunEdit(phase:int) =
    GlyphRunEdited(phase) of (GlyphRun(phase), GlyphEditStatus)

datatype GlyphViewKind =
      GlyphMissing
    | GlyphPresent

typedef GlyphView = @{
    kind = GlyphViewKind,
    core = GlyphCore,
    links = GlyphLinks,
    position = GlyphPosition
}

typedef GlyphSeed = @{
    glyph = natLte(65535),
    scalar = Nat,
    sourceStart = Nat,
    sourceEnd = Nat,
    cluster = Nat,
    mask = uint
}

(* owner is -1 exactly when found is false; otherwise the node id of the ligature owner. *)
typedef GlyphAssociationView = [b:bool][o:int | (b && o >= 0) || (~b && o == ~1)] @{
    found = bool(b),
    owner = int(o),
    component = GlyphComponents,
    components = GlyphComponents
}

datatype GlyphAttachmentCheck =
      AttachmentValid
    | AttachmentInvalid
    | AttachmentCycle

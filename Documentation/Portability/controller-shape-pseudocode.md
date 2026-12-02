# Procedural controller generator — executable pseudocode

This is the executable-level companion to `controller-shapes.md` and `controller-shape-pack.json`. It is written against the load path used by presets (`MPCGDGenome.applyModifications` → `getGridDrawing` → `GridGenerator.getLines/getPolys`) and is intended to be sufficient to regenerate every procedural controller without reading Swift.

The family summaries in `controller-shape-pack.json` are descriptive only. Where they disagree with this document, this document follows the source methods named below.

`reference/controller_geometry.py` is a runnable Python implementation of sections 3–8. `reference/build_reference.py` extracts the geometry methods from `Engine/GridGenerator.swift`, compiles them with `swiftc`, and asserts the two agree for all 729 `(shape, orientation, grain)` combinations at two sizes, both device classes, plus the shipped presets. `reference/controller-golden.json` holds the verified output for the 25 tuples the presets actually use, plus a fingerprint for every combination. Corrections found by that harness are already folded into this document.

## 1. Inputs

```text
controllerPack        0 = none, 1 = procedural grid, 2 = character image
controllerCollection  pack 1: shape family 0..8
controllerChoice      pack 1: orientation 0..8
gridGrain             0..8
gridSize              1..62
gridReflection        0..3
gridControl           0..8   (see section 7)
```

Reject `controllerPack` values 3–8. Only 0, 1 and 2 are implemented by the loader.

**Notation.** `a..b` is inclusive (Swift `...`); `a..<b` is exclusive (Swift `..<`); `int(x)` truncates; `ceil`/`round` return the same numeric type as their argument.

## 2. Coordinate spaces

There are four spaces. Do not mix them.

1. **Family space** — normalized unit square `[0,1] × [0,1]`, origin bottom-left (SpriteKit). All family generators emit points here.
2. **Sized space** — family space after the `gridSize` transform (section 4.1).
3. **Drawing canvas** — pack 1 renders on a fixed virtual canvas, not on the target scene:
   - iPhone: `636 × 1132` (`320*2-4`, `568*2-4`)
   - iPad: `764 × 1020` (`384*2-4`, `512*2-4`)
4. **Scene space** — the final `SKScene` size. The finished drawing image is scaled into `sceneSize` by the renderer.

`gridStartX/gridStartY` are additionally normalized against the `screenSize` argument, while clamping uses `fascinator.sceneSize`. These can differ when simulating one device on another; preserve both variables.

## 3. Primitive helpers

```text
Segment = (Point, Point)
Point   = (x, y)
# segment.a = first point, segment.b = second point

SHIFT_Y(lines, dy) -> list[Segment]
    return [((a.x, a.y + dy), (b.x, b.y + dy)) for (a, b) in lines]

RECT(x, y, w, h) -> list[Segment]
    # Order matters. Several families index or remove by position.
    if h == 0: return [((x, y), (x + w, y))]
    if w == 0: return [((x, y), (x, y + h))]
    return [
        ((x,     y),     (x + w, y)),      # 0 bottom
        ((x + w, y),     (x + w, y + h)),  # 1 right
        ((x,     y + h), (x + w, y + h)),  # 2 top
        ((x,     y),     (x,     y + h))   # 3 left
    ]

RECT_POLY(x, y, w, h) -> list[Point]
    return [(x, y), (x, y + h), (x + w, y + h), (x + w, y)]

DIAMOND(x, y, w, h) -> list[Segment]
    return [
        ((x + w/2, y),     (x + w,   y + h/2)),
        ((x + w,   y + h/2), (x + w/2, y + h)),
        ((x + w/2, y + h), (x,       y + h/2)),
        ((x,       y + h/2), (x + w/2, y))
    ]

DIAMOND_POLY(x, y, w, h) -> list[Point]
    return [(x + w/2, y), (x + w, y + h/2), (x + w/2, y + h), (x, y + h/2)]

OCTAGON(x, y, w, h) -> list[Segment]
    x0 = x; x1 = x + w/3; x2 = x + 2*w/3; x3 = x + w
    y0 = y; y1 = y + h/3; y2 = y + 2*h/3; y3 = y + h
    return [
        ((x0, y2), (x1, y3)),   # 0
        ((x1, y3), (x2, y3)),   # 1
        ((x2, y3), (x3, y2)),   # 2
        ((x3, y2), (x3, y1)),   # 3
        ((x3, y1), (x2, y0)),   # 4
        ((x1, y0), (x2, y0)),   # 5   note reversed start
        ((x1, y0), (x0, y1)),   # 6
        ((x0, y1), (x0, y2))    # 7
    ]

OCTAGON_POLY(x, y, w, h) -> list[Point]
    return [(x0,y2),(x1,y3),(x2,y3),(x3,y2),(x3,y1),(x2,y0),(x1,y0),(x0,y1)]

SPLIT_LINES(x1, y1, x2, y2, f, s) -> list[Segment]
    # Two collinear pieces with a gap between fraction f and fraction s.
    dx = x2 - x1; dy = y2 - y1
    return [
        ((x1, y1), (x1 + dx*f, y1 + dy*f)),
        ((x1 + dx*s, y1 + dy*s), (x2, y2))
    ]

RECT_WITH_HOLES(x, y, w, h, f, s) -> list[Segment]
    # Four sides, each split into two pieces; gap from f to s.
    if h == 0:
        return [((x,y),(x + w*f,y)), ((x + w*s,y),(x + w,y))]
    if w == 0:
        return [((x,y),(x,y + h*f)), ((x,y + h*s),(x,y + h))]
    return [
        ((x, y),           (x + w*f, y)),
        ((x + w*s, y),     (x + w, y)),
        ((x, y + h),       (x + w*f, y + h)),
        ((x + w*s, y + h), (x + w, y + h)),
        ((x, y),           (x, y + h*f)),
        ((x, y + h*s),     (x, y + h)),
        ((x + w, y),       (x + w, y + h*f)),
        ((x + w, y + h*s), (x + w, y + h))
    ]

DIAMOND_WITH_HOLES(x, y, w, h, f, s) -> list[Segment]
    return
        SPLIT_LINES(x + w/2, y,     x + w,   y + h/2, f, s) ++
        SPLIT_LINES(x + w,   y + h/2, x + w/2, y + h,  f, s) ++
        SPLIT_LINES(x + w/2, y + h, x,       y + h/2, f, s) ++
        SPLIT_LINES(x,       y + h/2, x + w/2, y,      f, s)

PATH(start, seg, directions) -> list[Segment]
    # Direction names are inverted in the source for the vertical axis.
    current = start
    for d in directions:
        if d == LEFT:  next = (current.x - seg, current.y)
        if d == RIGHT: next = (current.x + seg, current.y)
        if d == UP:    next = (current.x, current.y - seg)   # yes, minus
        if d == DOWN:  next = (current.x, current.y + seg)   # yes, plus
        emit (current, next)
        current = next

STRETCH_LINES(lines) / STRETCH_POLYS(polys)
    mult = 3/4 if simulating iPad else 9/16
    off  = (1 - mult) / 2
    for every point p: p.y = p.y * mult + off    # x unchanged

CENTRE_LINES_VERTICALLY(lines) / CENTRE_POLYS_VERTICALLY(polys)
    minY = min(all y); maxY = max(all y)
    yOff = (1 - (maxY - minY)) / 2 - minY
    add yOff to every y

# Conceptual pipeline helpers (framework-specific, not geometry):
# DISTANCE(a,b), POLYGON(...), SEGMENT(...), LOAD_PDF(...), BOUNDS_OF(...), CLAMP(...)
# "simulating iPad" means the running device is an iPhone while simulationIs == iPad.
```

## 4. Packaging pipeline

### 4.1 Size transform (applied by `getLines` and `getPolys`)

```text
SIZE(points, gridSize):
    scale  = gridSize / 62
    margin = (1 - scale) / 2
    return {
        x: margin + x * scale,
        y: margin + y * scale
    }
```

This is applied **after** the family generator, including after any internal `STRETCH_*` calls.

### 4.2 Dispatch

```text
FAMILY_LINES = [
    SQUARE_LINES, CIRCULAR_LINES, BIN_LINES, PACHINKO_LINES,
    STEP_LINES, ZIGZAG_LINES, MAZE_LINES, SEGREGATION_LINES,
    CONTAINER_LINES
]
FAMILY_POLYS = [
    SQUARE_POLYS, CIRCULAR_POLYS, BIN_POLYS, PACHINKO_POLYS,
    STEP_POLYS, ZIGZAG_POLYS, MAZE_POLYS, SEGREGATION_POLYS,
    CONTAINER_POLYS
]

GET_LINES(shape, orientation, grain, size):
    return SIZE(FAMILY_LINES[shape](orientation, grain), size)

GET_POLYS(shape, orientation, grain, size):
    return SIZE(FAMILY_POLYS[shape](orientation, grain), size)
```

### 4.3 Pack 1 construction (`getGridDrawing` + bounding box)

```text
BUILD_GRID(shape, orientation, grain, size, reflection, gridControl,
           startX, startY, screenSize, sceneSize, device):

    canvas = (636, 1132) if device.isPhone else (764, 1020)

    # (a) Grow gridSize only, never grain, until every line is >= 3 points.
    gs = size
    loop:
        lines = GET_LINES(shape, orientation, grain, gs)
        bad = false
        for (a, b) in lines:
            a2 = (a.x * canvas.w + 2, a.y * canvas.h)
            b2 = (b.x * canvas.w + 2, b.y * canvas.h)
            if DISTANCE(a2, b2) < 3:
                bad = true
                break
        if not bad: break
        gs = gs + 1

    polys = GET_POLYS(shape, orientation, grain, gs)

    # (b) Emit drawing paths. The +2 x offset applies to lines only.
    paths = []
    for poly in polys:
        for p in poly:
            y = p.y * canvas.h
            if device.isPhone and device.simulatingIPad:
                y = y * 3/4
            paths.append(POLYGON(p.x * canvas.w, y, closed=true, filled=true))
    for (a, b) in lines:
        for p in [a, b]:
            y = p.y * canvas.h
            if device.isPhone and device.simulatingIPad:
                y = y * 3/4
            paths.append(SEGMENT(p.x * canvas.w + 2, y))

    # (c) Bounding box uses the original gridSize, not the retried gs,
    #     and a half-scale scene size with useIconSize = true. It is a
    #     half-extent box: the controller is centred on the node.
    bbLines = GET_LINES(shape, orientation, grain, size)
    minX = min line x; maxX = max line x
    minY = min line y; maxY = max line y
    bb = RECT(minX * sceneSize.w * 0.5,
              minY * sceneSize.h * 0.5,
              (maxX - minX) * sceneSize.w * 0.5,
              (maxY - minY) * sceneSize.h * 0.5)
    if reflection > 1:
        bb = bb.applying(ROTATE_90_ABOUT_ORIGIN)   # CGAffineTransform(rotationAngle: PI/2)

    # (d) Placement: offsets seeded from screenSize, clamped against sceneSize.
    x = (startX / 60) * screenSize.w
    y = (startY / 60) * screenSize.h
    x = max(bb.w, x)
    y = max(bb.h, y)
    x = min(sceneSize.w - bb.w, x)
    y = min(sceneSize.h - bb.h, y)
    start = (x, y)

    attachment = (screenSize.w/2, screenSize.h/2) if gridControl == 3 else start

    # (e) Reflection is a node transform, not new geometry.
    ALTER_ORIENTATION(node, reflection, isGrid = true)   # see section 6

    return paths, start, attachment, bb
```

**Stretch for pack 1:** several family generators already call `STRETCH_*` internally. `GET_LINES/GET_POLYS` must not stretch again. See the matrix in section 5.

**Node transform (pack 1).** `BUILD_GRID` returns paths in canvas coordinates. `DrawingHandler.transformPointForPhysicsBody` maps them into node coordinates with `scale = 0.5 * artImageSize`: `p' = (p.x * scale - sceneWidth/2, -(p.y * scale - sceneHeight/2))`. `artImageSize` is not a preset field: the gene default is `0.8`, but the shipped base genomes set it to `1`, so gameplay uses `scale = 0.5`. This is a different scale from the placement box: placement width is `extent * sceneWidth/2`, drawn width is `extent * canvasWidth * 0.5 * artImageSize`. Because the canvas is about twice the scene and the drawing is centred on the node at `artImageSize = 1`, `bb.width` is a half-extent and the full drawn width is about twice `bb.width`. At `artImageSize = 1` the canvas centre lands within one point of the node origin; for other values the drawing is offset. `artImageBoundingBox` is produced by the same transform. Do not fold `artImageSize` into `gridSize`.

### 4.4 Pack 2 construction (character image)

```text
BUILD_CHARACTER(folder, filename, size, screenSize, sceneSize, gridControl, startX, startY):
    imageWidth      = 2 * sceneSize.w * (size / 62)
    image           = LOAD_PDF(folder, filename, imageWidth, imageWidth)
    controllerSize  = size / 62
    radius          = sceneSize.w * controllerSize * 0.5
    bb              = CHARACTER_BBOX(radius, folder, filename)
    start           = CLAMP_OFFSET(startX/60 * screenSize.w,
                                   startY/60 * screenSize.h, bb, sceneSize)
    attachment      = (screenSize.w/2, screenSize.h/2) if gridControl == 3 else start
    return image, start, attachment, bb

CLAMP_OFFSET(x, y, bb, sceneSize):
    x = max(bb.w, x)
    y = max(bb.h, y)
    x = min(sceneSize.w - bb.w, x)
    y = min(sceneSize.h - bb.h, y)
    return (x, y)

CHARACTER_BBOX(radius, folder, filename):
    # Normalized bounding box from the fat hull CSV for this character.
    b = BOUNDS_OF(fat_hull[filename without extension])
    return RECT((b.x - 0.5) * radius,
                (b.y - 0.5) * radius,
                b.w * radius,
                b.h * radius)
```

Notes:

- The PDF is rendered at `imageWidth × imageWidth`, then the node is sized to `sceneSize`; the visual character therefore occupies `2*size/62` of the scene width.
- The collision radius is `sceneSize.w * size/124`, i.e. half the image width. Preserve both values; do not normalise one to the other.
- `CHARACTER_BBOX` is evaluated twice with the same radius: `centreOffset = (0, 0)` for placement, and `centreOffset = sceneCentre` for `artImageBoundingBox` in `Fascinator`. The latter is the box used for collisions and attachment.
- `artImageColour` is set before the chromosome is committed: pack 1 uses `getGridShades(gridColour)[gridShade]`; pack 2 uses `getCharacterColour(collection, choice)` from the per-character colour table.
- `gridColour < 8` tints the image with `getGridShades(gridColour)[gridShade]` at `colorBlendFactor = 0.5`; `gridColour == 8` means no tint.
- Ball/character PDF lookup must be case-insensitive: the CSV names are title-cased while several on-disk folders and files are lowercase (`bugs/ant.pdf`, `fruit/apple.pdf`, …).

## 5. Which families stretch internally

| Family | `LINES` | `POLYS` |
|---|---|---|
| 0 Rectangle | yes, always at end | yes |
| 1 Circular | yes, always at end | yes |
| 2 Bins | **no** | `[]` |
| 3 Pachinko | yes, always at end | yes |
| 4 Blocks | **no** | **no** |
| 5 ZigZag | **no** | `[]` |
| 6 Maze 0/1 | **no** (early return) | `[]` |
| 6 Maze 2 | **no** | **no** |
| 6 Maze 3/4 | only if `grain > 4` | `[]` |
| 6 Maze 5 | uses its own `mult` + vertical centring, **not** `STRETCH_LINES` | same for polys |
| 6 Maze 6/7/8 | **no** | `[]` |
| 7 Dividers 2/3 | only the octagon part | `[]` |
| 7 Dividers 5 | split lines, before adding anchors | `[]` |
| 7 Dividers others | **no** | `[]` |
| 8 Containers 5 | yes, at end | `[]` |
| 8 Containers 8 | only the arc, then recentre | `[]` |
| 8 Containers others | **no** | `[]` |

## 6. Reflection

`gridReflection` is applied to the node after geometry generation (`alterNodeOrientation`).

```text
ALTER_ORIENTATION(node, reflection, isGrid):
    if isGrid:
        node.zRotation = [0, PI, PI/2, -PI/2][reflection]
        node.xScale = 1
    else:
        if characterNeedsFlip(...):
            node.xScale = 1
            node.zRotation = 0
            if reflection == 1: node.xScale = -1
            if reflection == 2: node.zRotation = PI/2
            if reflection == 3: node.zRotation = PI/2; node.xScale = -1
        else:
            node.zRotation = [0, PI, PI/2, -PI/2][reflection]
            node.xScale = 1
```

For pack 1 the bounding box is rotated by 90° when `reflection > 1`, even though the paths are rotated at render time. Do not rotate the generated points themselves.

## 7. `gridControl` side effects

```text
gridControl = 0  None        controlType = none;  joint = pin
gridControl = 1  Move        no change (dragMove)
gridControl = 2  Float       attachment.canRotate = true
gridControl = 3  Teleport    controlType = teleport; attachment = screenSize centre
gridControl = 4  Rotate      controlType = dragRotate; wall collision = 0;
                             anchorX = anchorY = 0; joint = pin
gridControl = 5  UpDown      joint = slider; sliderAxis = 90;
                             pack 1 wallOffScreenNess = (5,5);
                             pack 2 wallOffScreenNess = (bb.w, bb.h)
gridControl = 6  LeftRight   joint = slider; sliderAxis = 0;
                             same wallOffScreenNess overrides as 5
gridControl = 7  Chase       controlType = moveTowardsFinger; wall collision = 0
gridControl = 8  Grid        controlType = swipeOnGrid; gridX = gridY = 10;
                             imageGridSnap = true
```

`wallOffScreenNess` defaults to `(bb.w * 2, bb.h * 2)` for packs 1 and 2.

---

## 8. Family generators

All functions take `orientation in 0..8` and `grain in 0..8`. `LINES` returns `list[Segment]`; `POLYS` returns `list[list[Point]]`. Unless a family explicitly calls `STRETCH_*`, its output is un-stretched.

### 8.0 Rectangle — `getSquareLines` / `getSquarePolys`

```text
SQUARE_LINES(orientation, grain):
    lines = RECT(0, 0, 1, 1)
    seg = 1 / (grain + 2)
    remove = []

    if orientation in {0, 1} and grain > 0:
        lines = RECT(0, (1 - h)/2, 1, h) with h = 1 - 0.125*grain

    if orientation in {2,3,4,5,6}:
        remove.append(0)                          # bottom
        lines += [((0,0), (0.5 - seg/2, 0)),
                  ((0.5 + seg/2, 0), (1, 0))]
    if orientation in {3,4,5}:
        remove.append(1)                          # right
        lines += [((1,0), (1, 0.5 - seg/2)),
                  ((1, 0.5 + seg/2), (1, 1))]
    if orientation in {4,5,6}:
        remove.append(2)                          # top
        lines += [((0,1), (0.5 - seg/2, 1)),
                  ((0.5 + seg/2, 1), (1, 1))]
    if orientation == 5:
        remove.append(3)                          # left
        lines += [((0,0), (0, 0.5 - seg/2)),
                  ((0, 0.5 + seg/2), (0, 1))]

    if orientation == 7:
        seg = 1 / (grain + 3)
        lines = [((0,0), (1-seg,0)),
                 ((seg,1), (1,1)),
                 ((0,0), (0,1-seg)),
                 ((1,seg), (1,1))]
    if orientation == 8:
        seg = 1 / (grain + 3)
        lines = [((seg,0), (1-seg,0)),
                 ((seg,1), (1-seg,1)),
                 ((0,seg), (0,1-seg)),
                 ((1,seg), (1,1-seg))]

    lines = [line for i, line in enumerate(lines) if i not in remove]
    return STRETCH_LINES(lines)

SQUARE_POLYS(orientation, grain):
    if orientation == 0 and grain != 8:
        h = 1 - 0.125*grain
        return STRETCH_POLYS([RECT_POLY(0, (1-h)/2, 1, h)])
    return []
```

`remove` indexes the **original** four rect edges; the appended split edges follow them, so index-based removal stays valid. Orientation 1 is the same as 0 for lines but has no fill.

### 8.1 Circular — `getCircularLines` / `getCircularPolys`

```text
CIRCULAR_LINES(orientation, grain):
    onOff = true
    numSegs = grain + 3
    if orientation in {2,3,7}: numSegs = 2*grain + 6
    if orientation in {4,5,8}: numSegs = 3*grain + 6
    r = 0.5
    lines = []

    for pos in 1..numSegs:
        t1 = 2*PI*pos/numSegs
        t2 = 2*PI*(pos+1)/numSegs
        p1 = (0.5 + r*sin(t1), 0.5 + r*cos(t1))
        p2 = (0.5 + r*sin(t2), 0.5 + r*cos(t2))

        if orientation in {0,1}:
            lines += [(p1, p2)]
        elif orientation == 2 and onOff:
            lines += [(p1, p2)]
        elif orientation == 3 and onOff:
            lines += [(p1,p2), (p1,(0.5,0.5)), (p2,(0.5,0.5))]
        elif orientation in {4,5} and onOff and pos < numSegs - 1:
            if orientation == 4: lines += [(p1,p2)]
            lines += [(p1,(0.5,0.5)), (p2,(0.5,0.5))]
        elif orientation == 6:
            lines += [((0.5,0.5), p1)]
        elif orientation == 7 and onOff:
            t3 = 2*PI*(pos+0.5)/numSegs
            p3 = (0.5 + 0.2*sin(t3), 0.5 + 0.2*cos(t3))
            lines += [(p1,p2), (p1,p3), (p2,p3)]
        elif orientation == 8 and onOff:
            t3 = 2*PI*(pos+0.5)/numSegs
            p3 = (0.5 + 0.5*sin(t3), 0.5 + 0.5*cos(t3))
            p4 = (0.5 + 0.3*sin(t1), 0.5 + 0.3*cos(t1))
            p5 = (0.5 + 0.3*sin(t2), 0.5 + 0.3*cos(t2))
            lines += [(p3,p4), (p3,p5), (p4,p5)]

        if orientation in {4,5,8}:
            onOff = (pos % 3 == 0)
        else:
            onOff = not onOff

    return STRETCH_LINES(lines)

CIRCULAR_POLYS(orientation, grain):
    if orientation in {2,5,6}: return []
    numSegs = grain + 3
    if orientation in {2,3,7}: numSegs = 2*grain + 6
    if orientation in {4,5,8}: numSegs = 3*grain + 6
    r = 0.5

    if orientation == 0:
        poly = [ (0.5 + r*sin(2*PI*p/numSegs),
                  0.5 + r*cos(2*PI*p/numSegs)) for p in 1..numSegs ]
        return STRETCH_POLYS([poly])

    polys = []
    onOff = true
    for pos in 1..numSegs:
        p1, p2 = circumference points at pos and pos+1
        if orientation == 3 and onOff:
            polys.append([p1, p2, (0.5,0.5)])
        elif orientation == 4 and onOff and pos < numSegs - 1:
            polys.append([p1, p2, (0.5,0.5)])
        elif orientation == 7 and onOff:
            polys.append([p1, p2, p3(r=0.2)])
        elif orientation == 8 and onOff:
            polys.append([p3(r=0.5), p4(r=0.3), p5(r=0.3)])
        if orientation in {4,5,8}: onOff = (pos % 3 == 0)
        else: onOff = not onOff

    return STRETCH_POLYS(polys)
```

Orientation 1 has lines but no polygons. Orientation 2 has dashed lines and no polygons.

### 8.2 Bins — `getBinLines` / `getBinPolys`

```text
BIN_LINES(orientation, grain):
    lines = []
    numLines = grain + 1
    a = 0.2; m = 0.5; b = 0.8

    if orientation < 8:
        for lineNum in 0..grain+1:
            f = lineNum / numLines
            if orientation in {0,1,4,6}:
                lines += [((f,a), (f,b))]          # vertical partition
            else:
                lines += [((a,f), (b,f))]          # horizontal partition

        if orientation < 6:
            endLines = [
                ((0,b),(1,b)),   # 0
                ((0,a),(1,a)),   # 1
                ((b,0),(b,1)),   # 2
                ((a,0),(a,1)),   # 3
                ((0,m),(1,m)),   # 4
                ((m,0),(m,1))    # 5
            ]
            lines += [endLines[orientation]]
            if orientation == 1: lines += [endLines[0]]
            if orientation == 3: lines += [endLines[2]]
    else:
        numLines = numLines + 1
        for lineNum in 0..grain+2:
            f = lineNum / numLines
            lines += [((f,0),(f,1)), ((0,f),(1,f))]

    return lines          # NO stretch (source returns directly)

BIN_POLYS(orientation, grain): return []
```

### 8.3 Pachinko — `getPachinkoLines` / `getPachinkoPolys`

```text
PACHINKO_LINES(orientation, grain):
    numCols = 2 * (grain + 2)
    seg = 1 / (numCols + 1)
    shiftX = false
    lines = []

    for y in 0..int(numCols):
        xMax = numCols - 1 if shiftX else numCols
        for x in 0..int(xMax):
            if x % 2 == 0 and y % 2 == 0:
                sx = seg*x + seg if shiftX else seg*x
                sy = seg*y

                if orientation < 4:
                    r = RECT(sx, sy, seg, seg)
                    if orientation == 2: r.remove(0)          # drop bottom
                    if orientation == 3:
                        r.remove(2)                          # drop top
                        r[0].a.y += seg/2; r[0].b.y += seg/2 # lift bottom to mid
                    lines += r
                elif orientation == 4:
                    lines += DIAMOND(sx, sy, seg, seg)
                elif orientation == 5:
                    lines += [((sx, sy + seg/2), (sx + seg, sy + seg/2)),
                              ((sx + seg/2, sy), (sx + seg/2, sy + seg))]
                elif orientation == 6:
                    lines += [((sx, sy), (sx + seg, sy + seg)),
                              ((sx + seg, sy), (sx, sy + seg))]
                elif orientation == 7:
                    lines += OCTAGON(sx, sy, seg, seg)
                elif orientation == 8:
                    lines += [((sx, sy), (sx + seg/2, sy + seg)),
                              ((sx + seg, sy), (sx + seg/2, sy + seg))]
        if y % 2 == 0:
            shiftX = not shiftX

    return STRETCH_LINES(lines)

PACHINKO_POLYS(orientation, grain):
    if orientation not in {0,4,7}: return []
    numCols = 2 * (grain + 2)
    seg = 1 / (numCols + 1)
    shiftX = false
    polys = []

    for y in 0..int(numCols):
        xMax = numCols - 1 if shiftX else numCols
        for x in 0..int(xMax):
            if x % 2 == 0 and y % 2 == 0:
                sx = seg*x + seg if shiftX else seg*x
                sy = seg*y
                if orientation == 0: polys += [RECT_POLY(sx, sy, seg, seg)]
                if orientation == 4: polys += [DIAMOND_POLY(sx, sy, seg, seg)]
                if orientation == 7: polys += [OCTAGON_POLY(sx, sy, seg, seg)]
        if y % 2 == 0:
            shiftX = not shiftX

    return STRETCH_POLYS(polys)
```

Orientation 3's `remove(2)` then index-0 shift follows the source order: after removing the top edge, index 0 is still the bottom edge.

### 8.4 Blocks — `getStepLines` / `getStepPolys`

```text
STEP_LINES(orientation, grain):
    numSteps = grain + 3
    seg = 1 / numSteps
    a = 0.2; b = 0.8
    hAdd = (b - a) / ceil(numSteps / 2)
    stepHeight = 0
    midNum = -1
    if numSteps is even: midNum = ceil(numSteps / 2)

    lines = []
    for pos in 0..<int(numSteps):
        if pos < numSteps/2: stepHeight += hAdd
        elif pos != midNum:  stepHeight -= hAdd

        if orientation in {0,1}:
            r = RECT(seg*pos, b - stepHeight, seg, stepHeight)
        elif orientation in {2,3}:
            r = RECT(a, seg*pos, stepHeight, seg)
        elif orientation in {4,5}:
            r = RECT(seg*pos, a, seg, b - stepHeight)
        elif orientation in {6,7}:
            r = RECT(stepHeight, seg*pos, b - stepHeight, seg)
        elif orientation == 8:
            r = RECT(seg*pos, 0.5 - stepHeight/2, seg, stepHeight)
        lines += r

    return lines          # NO stretch

STEP_POLYS(orientation, grain):
    # Same loop and same stepHeight evolution.
    polys = []
    for pos in 0..<int(numSteps):
        update stepHeight as above
        if orientation == 0: polys += [RECT_POLY(seg*pos, b - stepHeight, seg, stepHeight)]
        if orientation == 2: polys += [RECT_POLY(a, seg*pos, stepHeight, seg)]
        if orientation == 4: polys += [RECT_POLY(seg*pos, a, seg, b - stepHeight)]
        if orientation == 6: polys += [RECT_POLY(stepHeight, seg*pos, b - stepHeight, seg)]
        if orientation == 8: polys += [RECT_POLY(seg*pos, 0.5 - stepHeight/2, seg, stepHeight)]
    return polys          # NO stretch
```

Odd orientations (1,3,5,7) draw lines but no fill. `midNum` prevents the middle step from decreasing on even step counts.

### 8.5 ZigZag — `getZigZagLines` / `getZigZagPolys`

```text
ZIGZAG_LINES(orientation, grain):
    numZigs = grain + 1
    seg = 1 / numZigs
    io = 0.1
    lines = []

    if orientation == 4: lines += [((0.5+io, 0), (0.5-io, 0))]
    if orientation == 5: lines += [((0, 0.5+io), (0, 0.5-io))]

    for pos in 0..<numZigs:
        s = pos * seg
        if orientation == 0:
            lines += [((s, 0.5-io), (s+seg/2, 0.5+io)),
                      ((s+seg/2, 0.5+io), (s+seg, 0.5-io))]
        elif orientation == 1:
            lines += [((s+seg/4, 0.5-io), (s+seg/2, 0.5+io)),
                      ((s+seg/2, 0.5+io), (s+0.75*seg, 0.5-io))]
        elif orientation == 2:
            lines += [((0.5-io, s), (0.5+io, s+seg/2)),
                      ((0.5+io, s+seg/2), (0.5-io, s+seg))]
        elif orientation == 3:
            lines += [((0.5-io, s+seg/4), (0.5+io, s+seg/2)),
                      ((0.5+io, s+seg/2), (0.5-io, s+0.75*seg))]
        elif orientation == 4:
            lines += [((0.5-io, s),         (0.5-io, s+seg/2)),
                      ((0.5-io, s+seg/2),   (0.5+io, s+seg/2)),
                      ((0.5+io, s+seg/2),   (0.5+io, s+seg)),
                      ((0.5+io, s+seg),     (0.5-io, s+seg))]
        elif orientation == 5:
            lines += [((s, 0.5-io),         (s+seg/2, 0.5-io)),
                      ((s+seg/2, 0.5-io),   (s+seg/2, 0.5+io)),
                      ((s+seg/2, 0.5+io),   (s+seg, 0.5+io)),
                      ((s+seg, 0.5+io),     (s+seg, 0.5-io))]
        elif orientation == 6:
            lines += [((s, 0.75-io), (s+seg/2, 0.75+io)),
                      ((s+seg/2, 0.75+io), (s+seg, 0.75-io)),
                      ((s, 0.25+io), (s+seg/2, 0.25-io)),
                      ((s+seg/2, 0.25-io), (s+seg, 0.25+io))]
        elif orientation == 7:
            # Lower row matches 8; upper row uses inverted vertical signs.
            lines += [((s, 0.25-io), (s+seg/2, 0.25+io)),
                      ((s+seg/2, 0.25+io), (s+seg, 0.25-io)),
                      ((s, 0.75+io), (s+seg/2, 0.75-io)),
                      ((s+seg/2, 0.75-io), (s+seg, 0.75+io))]
        elif orientation == 8:
            lines += [((s, 0.25-io), (s+seg/2, 0.25+io)),
                      ((s+seg/2, 0.25+io), (s+seg, 0.25-io)),
                      ((s, 0.75-io), (s+seg/2, 0.75+io)),
                      ((s+seg/2, 0.75+io), (s+seg, 0.75-io))]

    return lines          # NO stretch

ZIGZAG_POLYS(orientation, grain): return []
```

Orientations 7 and 8 differ only in the upper row's vertical sign.

### 8.6 Maze — `getMazeLines` / `getMazePolys`

```text
MAZE_LINES(orientation, grain):
    lines = []

    # --- 0 / 1: repeated zigzag rows, early return, no stretch ---
    if orientation in {0,1}:
        numZigs = 5
        numLines = grain + 2
        io = (1 / numLines) * 1.2
        yMove = (1 - io) / (numLines - 1)
        seg = (1 / numZigs) * 0.5          # = 0.1
        for lineNum in 0..<int(numLines):
            y = yMove * lineNum
            for s in 0..<int(numZigs):
                if orientation == 0:
                    lines += [((2*s*seg, y), (2*s*seg + seg, y + io)),
                              ((2*s*seg + seg, y + io), (2*s*seg + 2*seg, y))]
                else:
                    lines += [((y, 2*s*seg), (y + io, 2*s*seg + seg)),
                              ((y + io, 2*s*seg + seg), (y, 2*s*seg + 2*seg))]
        return lines

    # --- 2: winding path plus border runs ---
    if orientation == 2:
        seg = 1 / (grain + 5)
        steps = []
        for _ in 0..<(grain + 4):
            steps += [RIGHT, DOWN]
        top    = [RIGHT] * (grain + 3)
        left   = [DOWN]  * (grain + 4)
        right  = [DOWN]  * (grain + 3)
        bottom = [RIGHT] * (grain + 4)

        lines += PATH((0, seg), seg, steps)
        steps.remove_first(); steps.remove_last()
        lines += PATH((2*seg, 0), seg, steps)
        lines += PATH((2*seg, 0), seg, top)
        lines += PATH((1, 0), seg, right)
        lines += PATH((0, 1), seg, bottom)
        lines += PATH((0, seg), seg, left)
        return lines          # no stretch

    # --- 3 / 4: grid of squares or diamonds with gaps ---
    if orientation in {3,4}:
        stretch = (grain > 4)
        g = grain % 5
        square = 1 / (g + 3)
        for x in 0..(g + 2):
            for y in 0..(g + 2):
                f = 0.33
                s = 0.66
                holeWidth = (s - f) / (g + 2)
                if holeWidth < 0.05:
                    h = 0.05 * (g + 2)
                    f = 1 - (h / (1 / (grain + 2)))
                    s = 1 - f
                if orientation == 3:
                    lines += RECT_WITH_HOLES(x*square, y*square, square, square, f, s)
                else:
                    lines += DIAMOND_WITH_HOLES(x*square, y*square, square, square, f, s)
        if stretch: lines = STRETCH_LINES(lines)
        return lines

    # --- 5: octagon field, then vertical centring ---
    if orientation == 5:
        g = grain if grain < 6 else grain - 3
        mult = 3/4 if simulating iPad else 9/16
        square = 1 / (g + 2)
        yAdd = square * mult
        ratio = 1          # Swift infers Int for 4/3 and 16/9, so both are 1
        for x in 0..int(g + 1):
            for y in 0..int(round((g + 1) * ratio)):
                if grain < 6 or (x % 2 != y % 2):
                    lines += OCTAGON(x/(g+2) + square/5,
                                     y*yAdd + square/5,
                                     square*3/5,
                                     square*3/5*mult)
        return CENTRE_LINES_VERTICALLY(lines)

    # --- 6: alternating slanted rows ---
    if orientation == 6:
        y = 0
        seg = 1 / (grain + 2)
        for pos in 0..(grain + 1):
            if pos % 2 == 0: lines += [((0, y), (0.7, y + seg))]
            else:            lines += [((0.3, y + seg), (1, y))]
            y += seg
        return lines

    # --- 7: diagonal partitions ---
    if orientation == 7:
        seg = 1 / (grain + 1)
        lines += [((0,0), (1,1))]
        if grain > 0:
            for pos in 1..grain:
                p = seg * pos
                lines += [((0, p), (1-p, 1)),
                          ((p, 0), (1, 1-p))]
        return lines

    # --- 8: opposite diagonal partitions ---
    if orientation == 8:
        seg = 1 / (grain + 1)
        lines += [((0,1), (1,0))]
        if grain > 0:
            for pos in 1..grain:
                p = seg * pos
                lines += [((0, 1-p), (1-p, 0)),
                          ((p, 1), (1, p))]
        return lines

MAZE_POLYS(orientation, grain):
    if orientation == 2:
        seg = 1 / (grain + 5)
        polys = []
        for i in 0..grain+3:
            f = i * seg
            polys += [RECT_POLY(f, f + seg, seg, 1 - f - seg)]
            if i > 0:
                polys += [RECT_POLY(f + seg, 0, seg, f)]
        return polys

    if orientation == 5:
        g = grain if grain < 6 else grain - 3
        mult = 3/4 if simulating iPad else 9/16
        square = 1 / (g + 2)
        yAdd = square * mult
        ratio = 1          # same integer division as LINES
        polys = []
        for x in 0..int(g + 1):
            for y in 0..int(round((g + 1) * ratio)):
                if grain < 6 or (x % 2 != y % 2):
                    polys += [OCTAGON_POLY(x/(g+2) + square/5,
                                           y*yAdd + square/5,
                                           square*3/5,
                                           square*3/5*mult)]
        return CENTRE_POLYS_VERTICALLY(polys)

    return []
```

**Maze orientation 5 integer division.** The source writes `let ratio = ... ? 4/3 : 16/9` with integer literals, so Swift infers `Int` and `ratio == 1` on both device classes. The field is therefore `x in 0...g+1`, `y in 0...g+1`. Verified against the compiled `getLines`/`getPolys` output (`6,5,3` at size 61 yields 25 octagons, i.e. 5×5). Do not substitute 1.333/1.778.

### 8.7 Dividers — `getSegregationLines` / `getSegregationPolys`

```text
SEGREGATION_LINES(orientation, grain):
    lines = []

    # --- 0 / 1: single split with side walls ---
    if orientation in {0,1}:
        addOn = 0.03
        off = (9 - grain) * addOn
        f = 0.5 - off; s = 0.5 + off
        if orientation == 0:
            lines += SPLIT_LINES(0, 0.5, 1, 0.5, f, s)
            lines += [((0,0),(0,1)), ((1,0),(1,1))]
        else:
            lines += SPLIT_LINES(0.5, 0, 0.5, 1, f, s)
            lines += [((0,0),(1,0)), ((0,1),(1,1))]

    # --- 2 / 3: octagon arena with split opening ---
    if orientation in {2,3}:
        addOn = 0.025
        f = 0.2 + addOn * (grain + 1)
        w = 1 - 2*f
        lines += STRETCH_LINES(OCTAGON(f, f, w, w))   # 8 lines, indices 0..7
        y1 = lines[5].b.y
        y2 = lines[0].b.y
        lines.remove(2)                               # top edge
        lines.remove(5)                               # then original index 6
        if orientation == 2:
            lines += [((0,0),(0,1)), ((1,0),(1,1))]
            lines += SPLIT_LINES(0, 0.5, 1, 0.5, f, 1-f)
        else:
            lines += [((0,0),(1,0)), ((0,1),(1,1))]
            lines += SPLIT_LINES(0.5, 0, 0.5, 1, y1, y2)

    # --- 4: four split spokes from the centre ---
    if orientation == 4:
        off = (9 - grain) * 0.045
        f = 0.5 - off; s = 0.5 + off
        lines += SPLIT_LINES(0,   0.5, 0.5, 0.5, f, s)
        lines += SPLIT_LINES(0.5, 0.5, 1,   0.5, f, s)
        lines += SPLIT_LINES(0.5, 0,   0.5, 0.5, f, s)
        lines += SPLIT_LINES(0.5, 0.5, 0.5, 1,   f, s)

    # --- 5: triangular enclosure ---
    if orientation == 5:
        off = grain * 0.045
        lines += SPLIT_LINES(off,       1-off,   0.5,       off,      0.4, 0.6)
        lines += SPLIT_LINES(0.5,       off,     1-off,     1-off,    0.4, 0.6)
        lines += SPLIT_LINES(1-off,     1-off,   off,       1-off,    0.4, 0.6)
        lines = STRETCH_LINES(lines)
        lines += [((0,1), (lines[0].a.x, lines[0].a.y))]
        lines += [((lines[2].a.x, lines[2].a.y), (0.5, 0))]
        lines += [((lines[4].a.x, lines[4].a.y), (1, 1))]

    # --- 6: radial spokes ---
    if orientation == 6:
        numSegs = grain + 2
        for pos in 0..<numSegs:
            t = 2*PI*pos/numSegs
            lines += [((0.5,0.5), (0.5 + 0.5*sin(t), 0.5 + 0.5*cos(t)))]

    # --- 7 / 8: split plus funnel arrows ---
    if orientation in {7,8}:
        off = (9 - grain) * 0.03
        f = 0.5 - off; s = 0.5 + off
        yOff = 0.3
        xOff = 0.1 + grain * 0.03
        if orientation == 7:
            lines += SPLIT_LINES(0, 0.5, 1, 0.5, f, s)
            lines += [((0,0),(0,1)), ((1,0),(1,1))]
            lines += [((f, 0.5), (f - xOff, 0.5 + yOff)),
                      ((f, 0.5), (f - xOff, 0.5 - yOff)),
                      ((s, 0.5), (s + xOff, 0.5 + yOff)),
                      ((s, 0.5), (s + xOff, 0.5 - yOff))]
        else:
            lines += SPLIT_LINES(0.5, 0, 0.5, 1, f, s)
            lines += [((0,0),(1,0)), ((0,1),(1,1))]
            lines += [((0.5, f), (0.5 + yOff, f - xOff)),
                      ((0.5, f), (0.5 - yOff, f - xOff)),
                      ((0.5, s), (0.5 + yOff, s + xOff)),
                      ((0.5, s), (0.5 - yOff, s + xOff))]

    return lines

SEGREGATION_POLYS(orientation, grain): return []
```

For orientation 2/3, `lines.remove(2)` then `lines.remove(5)` are sequential on the shrinking list, exactly as in the source. Capture `y1`/`y2` **before** removing.

### 8.8 Containers — `getContainerLines` / `getContainerPolys`

```text
CONTAINER_LINES(orientation, grain):
    lines = []

    # --- 0: glass / V ---
    if orientation == 0:
        lX = 0.33 - grain*0.03
        rX = 0.66 + grain*0.03
        lines += [((0,0),(lX,1)), ((lX,1),(rX,1)), ((rX,1),(1,0))]

    # --- 1: bowl (fixed 35-segment arc) ---
    if orientation == 1:
        arc = []
        numSegs = 35
        first = int(numSegs * 0.25)          # 8
        last  = int(numSegs * 0.75)          # 26
        m = 1 - grain/10
        topY = 0; bottomY = 1
        for pos in first..last:
            t1 = 2*PI*pos/numSegs
            t2 = 2*PI*(pos+1)/numSegs
            p1 = (0.5 + 0.5*sin(t1), (0.5 - 0.5*cos(t1)) * m)
            p2 = (0.5 + 0.5*sin(t2), (0.5 - 0.5*cos(t2)) * m)
            arc += [(p1,p2)]
            topY = max(topY, p1.y, p2.y)
            bottomY = min(bottomY, p1.y, p2.y)
        moveBy = 0.5 - (topY - bottomY)/2 - bottomY
        lines += shift_y(arc, moveBy)

    # --- 2: bowl with grain-dependent opening ---
    if orientation == 2:
        numSegs = 25
        if grain % 3 == 0:  first = int(numSegs*0.15) - 3; last = int(numSegs*0.85) + 3
        elif grain % 3 == 1: first = int(numSegs*0.15) - 2; last = int(numSegs*0.85) + 2
        else:                first = int(numSegs*0.15) - 1; last = int(numSegs*0.85) + 1
        g = grain if grain % 3 == 0 else (grain - 1 if grain % 3 == 1 else grain - 2)
        m = 1 - g/10
        arc = []
        topY = 0; bottomY = 1
        for pos in first..last:
            t1 = 2*PI*pos/numSegs
            t2 = 2*PI*(pos+1)/numSegs
            p1 = (0.5 + 0.5*sin(t1), (0.5 - 0.5*cos(t1)) * m)
            p2 = (0.5 + 0.5*sin(t2), (0.5 - 0.5*cos(t2)) * m)
            arc += [(p1,p2)]
            topY = max(topY, p1.y, p2.y)
            bottomY = min(bottomY, p1.y, p2.y)
        moveBy = 0.5 - (topY - bottomY)/2 - bottomY
        lines += shift_y(arc, moveBy)

    # --- 3: angled funnel ---
    if orientation == 3:
        seg = 0.5 - grain*0.06
        lines += [((seg,0),(0,1)), ((0,1),(1,1)), ((1,1),(1-seg,0))]

    # --- 4: two-necked vessel ---
    if orientation == 4:
        seg = 0.5 - (grain + 2)*0.03
        neck = 0.5 - (1 - (grain + 1))*0.04
        lines += [((seg, 0), (seg, 1-neck)),
                  ((seg, 1-neck), (0, 1-neck)),
                  ((0, 1-neck), (0, 1)),
                  ((0, 1), (1, 1)),
                  ((1, 1), (1, 1-neck)),
                  ((1, 1-neck), (1-seg, 1-neck)),
                  ((1-seg, 1-neck), (1-seg, 0))]

    # --- 5: bowl with a neck, then stretch ---
    if orientation == 5:
        arc = []
        numSegs = 45
        first = grain + 1
        last  = numSegs - (grain + 2)
        topY = 0; bottomY = 1
        for pos in first..last:
            p1, p2 = arc points (no m scaling)
            arc += [(p1,p2)]
            topY = max(topY, p1.y, p2.y)
            bottomY = min(bottomY, p1.y, p2.y)
        p1 = arc.first.a
        p2 = arc.last.b
        neckLength = 0.2
        arc += [((p1.x, p1.y), (p1.x, p1.y - neckLength)),
                ((p2.x, p2.y), (p2.x, p2.y - neckLength))]
        topY = max(topY, p1.y - neckLength)
        bottomY = min(bottomY, p1.y - neckLength)
        moveBy = 0.5 - (topY - bottomY)/2 - bottomY
        lines = STRETCH_LINES(shift_y(arc, moveBy))

    # --- 6: U-shaped trough ---
    if orientation == 6:
        seg = 0.5 - (grain + 2)*0.03
        lines += [((0,0),(seg,0)), ((seg,0),(seg,1)),
                  ((seg,1),(1-seg,1)), ((1-seg,1),(1-seg,0)),
                  ((1-seg,0),(1,0))]

    # --- 7: diamond/chevron vessel ---
    if orientation == 7:
        seg = 0.5 - (grain + 2)*0.03
        lines += [((seg,0),(0,0.5)), ((0,0.5),(0.5,1)),
                  ((0.5,1),(1,0.5)), ((1,0.5),(1-seg,0))]

    # --- 8: goblet with stem ---
    if orientation == 8:
        arc = []
        numSegs = 31
        first = grain + 2
        last  = numSegs - (grain + 3)
        for pos in first..last:
            t1 = 2*PI*pos/numSegs
            t2 = 2*PI*(pos+1)/numSegs
            arc += [((0.5 + 0.5*sin(t1), 0.5 - 0.5*cos(t1)),
                     (0.5 + 0.5*sin(t2), 0.5 - 0.5*cos(t2)))]
        arc = STRETCH_LINES(arc)
        biggestY = max(all y in arc)
        leastY  = min(all y in arc)
        neckLength = 0.5
        height = biggestY - leastY
        addOn = (1 - (height + neckLength)) / 2
        lines = shift_y(arc, -leastY + addOn)
        lines += [((0.5, height + addOn),
                   (0.5, height + neckLength + addOn))]
        lines += [((0.25, height + neckLength + addOn),
                   (0.75, height + neckLength + addOn))]

    return lines

CONTAINER_POLYS(orientation, grain): return []
```

For orientation 1/2/5, the vertical centring is:

```text
moveBy = 0.5 - (topY - bottomY)/2 - bottomY
p.y  += moveBy
```

## 9. Shipped coverage

The 153 presets exercise only these 25 pack-1 tuples. Use them as golden cases before implementing all 9 × 9 × 9 × 62 combinations.

```text
(shape, orientation, grain, size, reflection)
(0,0,0,21,0)   (0,0,5,6,0)    (0,0,5,20,0)   (0,0,7,17,2)
(0,0,7,26,2)   (0,0,8,25,2)   (0,1,0,20,0)   (0,1,5,61,0)
(0,1,8,61,0)   (1,7,5,36,0)   (1,7,5,40,0)   (2,0,4,61,0)
(2,8,1,28,0)   (3,7,5,61,0)   (3,8,6,61,2)   (3,8,8,61,2)
(6,3,2,50,0)   (6,3,2,61,0)   (6,6,3,61,0)   (8,2,3,9,0)
(8,2,3,15,0)   (8,2,3,18,0)   (8,2,6,5,0)    (8,2,7,36,0)
(8,7,1,14,1)
```

Only 11 distinct `(shape, orientation)` pairs appear: `(0,0) (0,1) (1,7) (2,0) (2,8) (3,7) (3,8) (6,3) (6,6) (8,2) (8,7)`.

## 10. Validation checklist

1. **Per family:** compare line count, polygon count, and every endpoint against a reference implementation for `grain = 0` and `grain = 8`, all orientations.
2. **Stretch matrix:** confirm families 4, 5, 6 (except 3/4 with `grain > 4`), 7 (except 2/3 and 5) and 8 (except 5 and the arc in 8) are *not* stretched by the dispatcher.
3. **Ordering-sensitive families:** Rectangle (edge removal), Pachinko orientation 3 (`remove(2)` then lift index 0), Dividers 2/3 (`remove(2)` then `remove(5)`, capture `y1/y2` first), Dividers 5 (`lines[0]`, `[2]`, `[4]` after stretch).
4. **Retry loop:** use a small `gridSize` (e.g. `(8,2,6,5,0)` or `(0,0,5,6,0)`) and verify `gridSize` increments until every line is ≥ 3 drawing points; confirm `gridGrain` never changes.
5. **Size transform:** verify `margin + p*scale` with `scale = size/62` is applied after any family stretch.
6. **Drawing transform:** verify the `+2` x offset is on lines only, and that iPhone-simulating-iPad multiplies only the final `y` by `3/4`.
7. **Node scaling:** confirm the drawing/physics transform is `0.5 * artImageSize` (default `0.8`), independent of the placement box. The two must not be conflated.
8. **Bounds and placement:** verify pack 1 bounds use `sceneSize * 0.5` and the original `gridSize`; verify lower clamp is `bb.width/height`, not zero.
9. **Pack 2:** verify image width is `2 * sceneWidth * size/62`, collision radius is half that width, `gridColour == 8` disables tinting, and the bounding box is evaluated at `(0, 0)` for placement but at the scene centre for `artImageBoundingBox`.
10. **Reflection:** test all four values. Pack 1 uses the rotation table; pack 2 may flip for characters that require horizontal flips.
11. **Unsupported input:** reject `controllerPack` 3–8 and out-of-range shape/orientation/grain/size with a diagnostic instead of clamping silently.

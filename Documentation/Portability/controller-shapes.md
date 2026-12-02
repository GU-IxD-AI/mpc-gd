# Controller shape pack: construction guide

`controller-shape-pack.json` exports the procedural grid-controller catalog and its normalized construction contract. `character-controller-polygons.json` carries legacy outline data from `Engine/Design/mask/ControllerPolygons.json`; it is not read by the runtime collision path (runtime collision uses the `characters.csv` convex hulls and the `hulls/fat` / `hulls/slim` polygon CSVs). See `controller-shape-pseudocode.md` for executable-level pseudocode covering all nine families and the packaging pipeline.

## Which geometry is which

The gameplay controller choice has three modes (`controllerPack`): 0 = none, 1 = procedural grid, 2 = character-image controller. The nine families below apply only to mode 1. Mode 2 uses a character icon/resource and character collision bounds; its included polygon file is source outline data, not a replacement for all character PDFs or a grid-family definition.

| Shape index (`controllerCollection`) | Family | Source constructors |
|---:|---|---|
| 0 | Rectangle | `getSquareLines` / `getSquarePolys` |
| 1 | Circular | `getCircularLines` / `getCircularPolys` |
| 2 | Bins | `getBinLines` / `getBinPolys` |
| 3 | Pachinko | `getPachinkoLines` / `getPachinkoPolys` |
| 4 | Blocks | `getStepLines` / `getStepPolys` |
| 5 | ZigZag | `getZigZagLines` / `getZigZagPolys` |
| 6 | Maze | `getMazeLines` / `getMazePolys` |
| 7 | Dividers | `getSegregationLines` / `getSegregationPolys` |
| 8 | Containers | `getContainerLines` / `getContainerPolys` |

Each family supports orientation IDs 0–8 and grain values 0–8. Orientation is a per-family variant selector, not a shared 0/90/180/270-degree rotation. Grain also has family-specific meaning (cell count, segment count, gap, or shape proportion); it is not a universal resolution variable. Consult the named constructors in `Engine/GridGenerator.swift` for exact conditional formulas. The export JSON preserves those method names and the valid parameter ranges to avoid silently flattening these differences.

## Constructing the geometry

1. Select family using `controllerCollection`, variant using `controllerChoice`, grain using `gridGrain`, and normalized size using `gridSize`.
2. Run the family line constructor. It returns independent line segments in the unit-square coordinate space. Run the matching polygon constructor for filled regions and physics bodies. Every returned physics polygon must remain convex; several families intentionally return no polygons.
3. Apply the source's `stretchLines` / `stretchPolys` transform when invoked by that family. The selected simulation aspect ratio is 9:16 for iPhone and 3:4 for iPad; stretching scales y and centers it within the unit square.
4. Apply size: `scale = gridSize / 62`, `margin = (1 - scale) / 2`, then `x' = margin + x*scale`, `y' = margin + y*scale`.
5. Convert sized points to drawing points: `(x' * canvasWidth, y' * canvasHeight)`. For pack 1 the canvas is the fixed virtual canvas (636×1132 iPhone / 764×1020 iPad) detailed in `controller-shape-pseudocode.md`, not necessarily the scene size; the finished image is then scaled into `sceneSize`. A line becomes a wall/segment; a polygon becomes a filled shape and a convex physics polygon. The original `getGridDrawing` applies the small `+2` drawing-point x offset to lines only and, when simulating iPad on iPhone, an extra 3/4 y adjustment.
6. Apply `gridReflection` after geometry generation using the app's orientation routine. It is independent of family orientation.

The source constructs the actual gameplay drawing in `MPCGDGenome.getGridDrawing`: it increases the effective `gridSize` only (never `gridGrain`) until every generated line segment is at least 3 scene points long. The line-length check includes the `+2` scene-point x offset, so polygon-only families and polygon points do not participate. The generator UI preview (`GridGenerator.getGridIcon`) instead renders normalized lines/polygons into a fixed-aspect preview canvas and may not include this gameplay adjustment.

## Family construction summaries

The compact summary for each family is in `controller-shape-pack.json`. At a high level: Rectangle builds square/inset boundaries and openings; Circular builds polygonal circumferences, spokes, wedges, or rings; Bins builds axis-aligned bins; Pachinko builds a staggered cell lattice; Blocks builds repeated stepped regions; ZigZag builds repeated sawtooth paths; Maze contains several distinct path/grid constructions selected by orientation; Dividers creates split areas and gaps; Containers builds open vessel outlines. The source method references are the detailed executable definition—port their branches and helper calls rather than approximating a family from its name.

## Outline polygon data

`character-controller-polygons.json` retains the original five keyed outline sets and all points, in order. Coordinates are normalized character-relative values, not pixels. Preserve the groups and point winding/order when applying them. The original JSON does not provide labels for every contour's semantic role; avoid assuming that every contour is a solid fill or a collision boundary without checking the consumer.

## Regenerating

From anywhere (the script resolves paths relative to itself) run:

```sh
python3 Documentation/Portability/export_controller_shapes.py         # regenerate
python3 Documentation/Portability/export_controller_shapes.py --check # verify
```

The exporter reads `Engine/Design/mask/ControllerPolygons.json` and emits both JSON files. Procedural geometry remains parameterized rather than baking every 9 × 9 × 9 combination into static coordinates, since source behavior is defined by its per-family constructors and aspect-ratio transforms.

To verify the procedural generator itself, run `python3 Documentation/Portability/reference/build_reference.py --check`. It compiles the geometry methods lifted from `Engine/GridGenerator.swift` and compares them with `reference/controller_geometry.py` across the full matrix; the committed `reference/controller-golden.json` contains the verified output for the shipped tuples.

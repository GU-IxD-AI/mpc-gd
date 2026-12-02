# Load-time chromosome mapping specification

## Scope and authority

This describes the runtime path used when a preset is loaded, rather than editor widgets or gene presentation. The primary implementation is `Engine/MPCGDGenome.swift`: `decodeFromBase64` → `decode` → `applyModifications(_:screenSize:)`. `MainScene.addPresets(_:)` reads each line as `encoding,name`, decodes it, and saves the resulting genome. The encoding codec and field order are defined by `Base2Decoder` / `MPCGDGenome.decode` in the same file and `Base64` in `Engine/Base62.swift`.

The preset `MPCGDGenome` is an intermediate representation. `applyModifications` writes values into `GameplayChromosome` genes and `Fascinator` runtime state. For behavior parity, port the loading conversion, not just the UI chromosome editor's gene ranges.

## Genome field order

Version 1 begins with `version` (encoded from interval 1–9; current value 1), followed by the fields below. The white and blue groups each use the same sequence:

1. `CriticalClusterSize` (index into `[0,2,3,4,5,6,7,8,9]`)
2. `ExplodeScore` (index into `MPCGDGenome.getScores()`)
3. `TapAction` (integer 0–8)
4. `TapScore` (index into `getScores()`)
5. `Sizes` (8-bit inclusion mask)
6. `BallIconPack`, `BallCollection`, `BallChoice` (0–8 each)
7. `EdgeSpawnPositions`, `MidSpawnPositions`, `CentralSpawnPositions` (4-bit masks each)
8. `SpawnRate` (index into `MPCGDGenome.spawnRates`)
9. `ScoreZones` (5-bit mask)
10. `ZoneScore` (index into `getScores()`)
11. `MaxOnScreen` (0–30 preset index)
12. `ControllerCollisionScore` (index into `getScores()`)
13. `Bounce`, `Noise` (0–8)
14. `Speed` (1–9)
15. `Rotation` (0–2)

After white and blue: `mixedCriticalClusterSize` (index into `[0,2,3,4,5,6,7,8,9]`), `mixedExplodeScore` (score index); controller fields `controllerPack`, `controllerCollection`, `controllerChoice`, `gridGrain`, `gridSize`, `gridColour`, `gridShade`, `gridControl`, `gridStartX`, `gridStartY`, `gridReflection`; audio fields `soundtrackPack`, `musicChoice`, `ambiance1…5`, `channelVolume1…5`, `channelTempo1…5`, `sfxPack`, `sfxBooleans`, `soundtrackMasterVolume`, `sfxVolume`; then `backgroundPack`, `backgroundChoice`, `backgroundShade`, `ballControllerExplosions`, `pointsToWin` (index into `winningScores`), `gameDuration` (index into `gameDurations`), `numLives`, and `dayNightCycle`.

The source code's `encode` and `decode` methods are authoritative for each field's bit width, offset, and choice table. Multiword strings use `&` block separators; chunks can also be concatenated when an encoded uint64 occupies the maximum 11 characters. Do not substitute standard Base64 decoding.

## Load-time conversions

### Ball size mask → radius in scene points

For each color, `Sizes` is a bitmask. For each set bit `i` from 0 through 7, `applyModifications` adds `sizeNums[i]` to the runtime size list, where `sizeNums = [3,7,11,15,19,23,27,31]`. `Ball.chooseRadius` randomly selects one of those values as the ball radius in SpriteKit scene points. `Ball.createIcon` uses `Int(radius) * 2` as the sprite diameter in scene points; approximate physical pixel diameter is `2 * radius * effectiveRenderScale` (typically the SKView/screen content scale, but device and simulation dependent). An empty mask falls back to radius 64 (128 scene-point diameter). The maximum selected radius is also used to set each side's minimum spawn distance from friend/foe as twice that radius, mapped through the destination gene's `mapValueToInt`. See [`bitmask-mapping.md`](bitmask-mapping.md#preset-ball-sizes--onscreen-dimensions) for per-bit dimensions and source links.

### Spawn-position masks → screen coordinates

`getSpawnAts` expands each of the three 4-bit masks least-significant-bit first and takes the first four booleans from each. The 12 resulting booleans are applied in this order:

| index | category | enabled edge/segment | coordinate |
|---:|---|---|---|
| 0 | edge | full top | horizontal line at `y = sceneHeight + 30`; `x = 2…sceneWidth-2` |
| 1 | edge | full bottom | `y = -30`; full x span |
| 2 | edge | full left | `x = -30`; `y = 2…sceneHeight-2` |
| 3 | edge | full right | `x = sceneWidth + 30`; full y span |
| 4 | mid | top middle third | `y = sceneHeight + 30`; x from 33% to 66% |
| 5 | mid | bottom middle third | `y = -30`; x from 33% to 66% |
| 6 | mid | left middle third | `x = -30`; y from 33% to 66% |
| 7 | mid | right middle third | `x = sceneWidth + 30`; y from 33% to 66% |
| 8 | central | top central tenth | `y = sceneHeight + 30`; x from 45% to 55% |
| 9 | central | bottom central tenth | `y = -30`; x from 45% to 55% |
| 10 | central | left central tenth | `x = -30`; y from 45% to 55% |
| 11 | central | right central tenth | `x = sceneWidth + 30`; y from 45% to 55% |

The same generated list is assigned to friend (blue) and foe (white) separately. Coordinates are based on `fascinator.sceneSize`; that size can be adapted for device/simulation aspect ratio before conversion. The integer ranges in the implementation are inclusive.

### Spawn rate index → balls per second

`SpawnRate` indexes this table, in order: `[0.1,0.2,0.3,0.4,0.5,0.6,0.7,0.8,0.9,1.0,1.2,1.4,1.6,1.8,2.0,2.2,2.4,2.6,2.8,3.0,3.5,4.0,4.5,5.0,5.5,6.0,6.5,7.0,7.5,8.0,8.5,9.0]`. This is then mapped into the runtime `numPerSecond` gene.

### Speed index → attraction

For white and blue independently, let `s` be the 1-based `Speed` value. The load path computes `v = -1.9 + 2.9 * ((s - 1) / 9)`. If `v < 0`, it halves `v`. Runtime attraction is set to `100 + round(v * 100)` and passed through the runtime gene's integer mapping. Do not replace this with a linear speed scale.

### Bounce, noise, rotation, and collision

* `Bounce` maps to `value / 10`, then through the runtime bounciness gene.
* `Noise` maps to `value / 10`, then through noise-strength mapping. Noise waviness defaults to 0.1 and becomes 0.5 when the preset noise value is greater than 7.
* `Rotation=0`: angular velocity 0, rotation allowed. `1`: angular velocity 7, rotation allowed. `2`: angular velocity 0, rotation disabled.
* Critical cluster size maps from its choice index to `[0,2,3,4,5,6,7,8,9]`; zero selects bounce collision, nonzero selects stick collision for same-color or mixed collisions.
* `ballControllerExplosions`: 1 destroys foes on image contact; 2 destroys friends; 3 destroys either; otherwise image contact bounces.

### Score, game end, and screen-relative controller position

`ExplodeScore`, `TapScore`, `ZoneScore`, and controller-collision score are choice indices into `getScores()` (values from -90 through 90, with the exact nonuniform options defined in source). `pointsToWin` indexes `winningScores`; `gameDuration` indexes `gameDurations` (seconds; 0 means no duration); `numLives` is copied to `Fascinator.livesLeft`.

`gridStartX`/`gridStartY` are normalized 0–60 coordinates: initial offsets are `(value / 60) * screen width/height`. For a nonzero controller pack, offsets are clamped by the controller bounding box to keep the controller in scene bounds. Controller mode and drawing/size conversions depend on `controllerPack`, `gridControl`, device class, and calculated bounds; see `applyModifications` lines 1235 onward.

### Controller geometry: generation, sizing, and placement

The procedural controller (`controllerPack == 1`) is defined by three indices, `controllerCollection` (shape family 0–8), `controllerChoice` (family orientation 0–8), and `gridGrain` (0–8), plus `gridSize` (1–62). Sections 4 and 8 of [`controller-shape-pseudocode.md`](controller-shape-pseudocode.md#4-packaging-pipeline) are the normative generator: they give the packaging steps and every family's base lines and polygons as normalised 0–1 coordinates with the origin at the bottom left. [`reference/controller_geometry.py`](reference/controller_geometry.py) is a runnable implementation, and [`reference/controller-golden.json`](reference/controller-golden.json) records the verified output for the 25 tuples shipped by the presets.

1. **Generate the family geometry.** Pick `getLines`/`getPolys` for the family and feed `orientation` and `grain`. Some families apply an internal vertical stretch (section 5 of the pseudocode): multiply `y` by `9/16` for iPhone or `3/4` for iPad and add `(1 - multiplier)/2`, where the device class is `DeviceType.simulationIs`. Rectangle, Circular, Pachinko, Dividers 2/3 (octagon part only), Dividers 5 (before anchors), and Containers 5/8 use this transform; Bins, Blocks, ZigZag, and most Maze/Dividers orientations do not.
2. **Apply `gridSize`.** With `scale = size/62` and `margin = (1 - scale)/2`, every coordinate becomes `margin + value * scale`. This shrinks the 0–1 geometry about the centre. It is applied identically to lines and polygon points.
3. **Draw on a fixed canvas.** `getGridDrawing` is called with a size chosen by the *physical* device, not the simulated one: `636 × 1132` on iPhone, `764 × 1020` on iPad. Lines map `x' = x * width + 2`, `y' = y * height`; polygon points map `x' = x * width`, `y' = y * height`. Note the `+2` is applied to lines only, so outlines and fills are offset horizontally by two points. On a physical iPhone simulating an iPad, both line and polygon `y'` are additionally multiplied by `3/4`.
4. **Transform into node coordinates.** These paths stay in canvas coordinates. When the controller node is built, `DrawingHandler.transformPointForPhysicsBody` maps them again with `scale = 0.5 * artImageSize`: `x' = x * scale - sceneWidth/2`, `y' = -(y * scale - sceneHeight/2)`. `artImageSize` is **not** a preset field: the ImageAndLighting gene default is `0.8`, but every shipped base genome (`Engine/Genomes/*_genome.json`) sets it to `1`, so gameplay normally uses `scale = 0.5`. This is a different scale from the placement box: placement width is `(maxX - minX) * sceneWidth/2`, drawn width is `(maxX - minX) * canvasWidth * 0.5 * artImageSize`. Because the canvas is about twice the scene and the drawing is centred on the node at `artImageSize = 1`, `bb.width` is effectively a half-extent and the full drawn width is about twice `bb.width`. At `artImageSize = 1` the canvas centre lands within one point of the node origin; for other values the drawing is offset. `DrawingHandler.getBoundingBox` uses the same transform, and that box becomes `artImageBoundingBox` for collisions and attachment.
5. **Retry degenerate segments.** Starting from the preset `gridSize`, recompute the lines and test each segment's pixel length; if any segment is shorter than 3, increment the working size and repeat. This only ever raises the size, never the grain. When the loop exits, the working size is used for the polygons **and** the lines. But the subsequent bounding-box call passes the original `gridSize`, so a preset whose drawing was enlarged during retry has a slightly undersized bounding box. Reproduce this if placement must match exactly.
6. **Compute the pack-1 bounding box.** Call `getBoundingBox(fascinator.sceneSize * 0.5, ..., size: gridSize, useIconSize: true)`. Each axis starts from `[min = 1, max = 0]` and is expanded by the line coordinates, then the extent is multiplied by `sceneWidth/2` and `sceneHeight/2`. For geometry inside the unit square this is exactly its extent; geometry that overshoots a bound is clipped against the opposite default (for example, x values above 1 cannot pull the minimum below 1). Reflections 2 and 3 rotate this rectangle by `+π/2` for bounding purposes; reflection 1 does not rotate it. The result is a **half-extent** box, not the full drawing size: the controller is centred on the node, and its full width is about `canvasWidth/sceneWidth` times `bb.width` (roughly 2).
7. **Position the controller.** Start offsets are `x = gridStartX/60 * screenWidth`, `y = gridStartY/60 * screenHeight`. Take `x = max(bb.width, x)`, `y = max(bb.height, y)`, then clamp to `sceneWidth - bb.width` and `sceneHeight - bb.height`. Because `bb.width/height` are half-extents, these clamps keep the controller centre far enough from each edge for the whole drawing to stay on screen. They use the full `sceneSize`, while the bounding box used the half-size, so do not substitute one size for the other. If `gridControl == 3` the attachment point is `(screenWidth/2, screenHeight/2)` using the original `screenSize` argument; otherwise it is the start position.
8. **Wall separation.** `LAF.wallOffScreenNess = (bb.width * 2, bb.height * 2)` for pack 1.

The character controller (`controllerPack == 2`) uses `controllerCollection` and `controllerChoice` as collection/character indices instead:

* Image width is `2 * sceneWidth * gridSize/62`; `controllerSize = gridSize/62`.
* Collision radius is `sceneWidth * controllerSize * 0.5`, exactly half the image width. The bounding box comes from the character's fat polygons and bounds (see [`character-collision.json`](character-collision.json)); it is evaluated at offset `(0, 0)` for placement and again at the scene centre for `artImageBoundingBox`, which drives collisions and attachment.
* Reflections 2 and 3 again rotate the bounding box by `+π/2`.
* `gridColour < 8` tints the controller with `getGridShades(gridColour)[gridShade]`; `gridColour == 8` disables tint. `artImageColour` for pack 2 is `getCharacterColour(collection, choice)` (first RGB triplet in [`colour-tables.json`](colour-tables.json)).
* `LAF.wallOffScreenNess` is `(bb.width * 2, bb.height * 2)`, or `(bb.width, bb.height)` when `gridControl` is 5 or 6.

Reflections are rendered with rotations `[0, π, π/2, -π/2][gridReflection]` (with an additional horizontal flip for a few character sprites on one side); only the bounding-box calculation treats IDs 2 and 3 identically. Controller colours, named colours, grid shades, background/music/ambiance/SFX identifiers, and collision hulls are in [`colour-tables.json`](colour-tables.json), [`resource-catalogs.json`](resource-catalogs.json), and [`character-collision.json`](character-collision.json).

### Values that remain resource IDs / bitfields

Icon collection/choice, controller collection/choice, soundtrack/music/ambiance/SFX packs, and background pack/choice/shade are identifiers into the app's bundled resource tables, not physical units. `ScoreZones` and `sfxBooleans` remain masks; bit `i` is tested least-significant-bit first. Port the corresponding asset catalog and enum/table ordering or provide equivalent resources. A matching integer alone does not guarantee matching visuals or sound.

For the complete bit-by-bit definitions—including size masks, side-specific spawn masks, sound allow-list bits, score-zone bits, controller-contact flags, and runtime wall-edge collision masks—see [`bitmask-mapping.md`](bitmask-mapping.md).

## Runtime mapping boundary

The runtime `GameplayChromosome` contains many more genes than the preset's compact genome. `applyModifications` also sets defaults and derives collision rules, score contributions, sound allow-lists, controller art, and end conditions. A compatible port must reproduce these side effects and ranges; copying only the listed preset fields is insufficient. Treat `FloatGene.mapValueToInt` / `Gene.mapIntToValue` and the source range definitions as authoritative for serialized runtime gene indices.

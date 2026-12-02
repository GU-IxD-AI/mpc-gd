# Chromosome bitmask mapping

This is a focused lookup for fields that are interpreted with bit tests or as small flag sets in the game-loading/runtime code. Values are integer masks: bit `n` is set when `(value & (1 << n)) != 0`. Unless a row explicitly says otherwise, bit 0 is the least-significant bit (LSB). These masks are **not** all coordinates, percentages, radii, or screen dimensions.

## Preset-genome masks and flags

| Field | Width / range | Bit / value meaning | Load-time effect | Spatial? |
|---|---:|---|---|---|
| `whiteSizes`, `blueSizes` | 8 bits, 0–255 | Bits 0–7 select radii `[3,7,11,15,19,23,27,31]`, respectively. | Each enabled value is added to the foe/white or friend/blue runtime `sizes` list. `Ball.chooseRadius` randomly chooses from that list; empty list falls back to 64. These are scene-point radii, not mask coordinates or screen ratios. | **No** |
| `whiteEdgeSpawnPositions`, `whiteMidSpawnPositions`, `whiteCentralSpawnPositions`; corresponding `blue...` fields | 4 bits each, 0–15 | In each 4-bit value, bit 0=top, bit 1=bottom, bit 2=left, bit 3=right. | `getSpawnAts` expands each category's 4 bits, then concatenates edge, mid, central groups to form 12 switches. | **Yes**; only these switch values choose screen-relative spawn edges/segments. Pixel/scene-point coordinates are generated at load time; see `mapping-spec.md`. |
| `whiteScoreZones`, `blueScoreZones` | 5 bits, 0–31 | Bit 0=top edge, 1=right edge, 2=bottom edge, 3=left edge, 4=all four corners. | Enables zone-score labels and corresponding score-zone/dead-zone behavior. Value and enabled positions are assigned to `Fascinator.scoreZone` / `deadZone`; the score amount is a separate field. | No absolute positions in the genome; rendered around the game object's bounds. |
| `sfxBooleans` | 8 bits, 0–255 | Bit 0=bounce, 1=gain points, 2=lose points, 3=tap, 4=win game, 5=lose game, 6=explode, 7=lose life. | Builds `MPCGDSounds.soundsAllowed`; an unset bit suppresses that event sound. The sound selected also depends on `sfxPack`. | **No** |
| `ballControllerExplosions` | 2-bit value, 0–3 | Treat bit 0 as “destroy foe/white on controller contact”; bit 1 as “destroy friend/blue on controller contact”. 0=neither, 1=foe only, 2=friend only, 3=both. | Load-time maps enabled side(s) to `destroyFoe` / `destroyFriend` image collision; disabled side(s) bounce. | **No** |

### Spawn segment details

The 12 booleans are ordered as `edge[0..3]`, then `mid[0..3]`, then `central[0..3]`; the above/below/left/right order is the table above. Their actual positions are generated relative to `fascinator.sceneSize`:

* **Edge:** top at `y=height+30`; bottom at `y=-30`; left at `x=-30`; right at `x=width+30`. Each spans almost the full other dimension.
* **Mid:** the same four edges, restricted to the middle third of the other dimension (integer boundaries at 33% and 66%).
* **Central:** the same four edges, restricted to the middle tenth (45%–55%).

The bitmask itself is a categorical selector, not a coordinate, ratio, or pixel value. Its selected world/scene coordinates are recalculated for each scene size.

## Preset ball sizes → onscreen dimensions

The selected size value is the ball **radius in SpriteKit scene coordinates**. `Ball.createIcon` computes `diameter = Int(radius) * 2` and constructs an `SKSpriteNode` of that width and height; `Ball.getPhysicsBody` receives the same radius. Thus the source's geometry is:

| Set bit | Radius (scene points) | Sprite diameter (scene points) | Approx. display pixels at render scale `s` |
|---:|---:|---:|---:|
| 0 | 3 | 6 | `6 × s` |
| 1 | 7 | 14 | `14 × s` |
| 2 | 11 | 22 | `22 × s` |
| 3 | 15 | 30 | `30 × s` |
| 4 | 19 | 38 | `38 × s` |
| 5 | 23 | 46 | `46 × s` |
| 6 | 27 | 54 | `54 × s` |
| 7 | 31 | 62 | `62 × s` |

If the size mask is zero, `Ball.chooseRadius` returns radius 64: diameter 128 scene points, approximately `128 × s` display pixels. `s` is the effective scene-to-device-pixel render scale (normally the `SKView`/screen content scale, e.g. 2 or 3 on Retina iOS devices). This repo does not promise a fixed `s` across devices or simulation modes, so do not bake a universal pixel number into preset data. For a game-space-to-view conversion, first apply the active `SKScene` scale mode and `SKView` presentation transform, then multiply view points by the view's content scale factor to obtain physical pixels.

**Source links:** `Engine/MPCGDGenome.swift` (`sizeNums`, `applyModifications`); `Engine/Ball.swift` (`chooseRadius`, `createIcon`); `Engine/CharacterIconHandler.swift` (`getPhysicsBody`).

## Runtime chromosome edge-collision masks

These are runtime `GameplayChromosome` fields, not separate compact-genome bitfields in the preset JSON. A port that creates the runtime model still needs to interpret them as follows:

| Runtime field | Bit mapping | Meaning |
|---|---|---|
| `friend.wallCollision`, `foe.wallCollision`, `imageWallCollision` | bit 0=bottom, bit 1=right, bit 2=top, bit 3=left | Enables collision with each corresponding wall edge. The ordering follows `Edge.allEdges = [bottom,right,top,left]`; `Fascinator.addWalls` tests each edge's mask. `imageWallCollision` controls the art/controller image; friend/foe masks control those ball types. |

The preset loader sets `imageWallCollision` to 15 by default for its generated controller, i.e. all four walls. Ball wall masks are runtime chromosome settings and should be initialized from the same defaults and load logic as the app rather than inferred from `whiteEdgeSpawnPositions` or `blueEdgeSpawnPositions`.

## Similar small integers that are not bitmasks

Do not split these values into bits:

* `gridReflection` (0–3) is a reflection/orientation ID passed to `CharacterIconHandler.alterNodeOrientation` / `GridGenerator`, not a four-option bitmask.
* `gridControl`, `controllerPack`, color/shade, character, music, SFX pack, and background pack/choice fields are table/enum indices.
* `whiteTapAction` / `blueTapAction` are action indices; score values are lookup-table indices at encoding time and expand to signed score amounts.
* `whiteScoreZones` / `blueScoreZones` are masks, but their fifth bit is the combined four-corner option—not a fifth edge.

## Source references

The mapping follows `MPCGDGenome.getBinaryBreakdown`, `applyModifications`, `getSpawnAts`, `addSpawnLocations`, `Ball.chooseRadius`, and the score-zone rendering in `GeneratorScreen`; SFX order is `MPCGDAudioPlayer.MPCGDSounds.sounds`; wall ordering is `Edge.allEdges` and `Edge.mask` in `Engine/Edge.swift`.

# Porting TODO

## Done

- [x] Implement the custom MPCGD base-64 integer and bit-field decoder in the export generator from `MPCGDGenome.decodeFromBase64` and `Base2Decoder`.
- [x] Add an encode/decode round-trip check to the export generator (all 153 presets reproduce their stored strings).
- [x] Confirm genome v1 field order, interval widths, and choice tables against the current source. Every table size affects the following bit offsets, so the round-trip is the proof: all 153 records re-encode exactly. The `gameDurations` table has 62 entries, not 66.
- [x] Document the scene coordinate origin, size/aspect-ratio adaptation, and device scaling policy; see `mapping-spec.md` ("Controller geometry") and `controller-shape-pseudocode.md` sections 2 and 4.
- [x] Export the asset lookup tables: `character-collision.json`, `colour-tables.json`, `resource-catalogs.json`. They use folder and filename only, never paths.
- [x] Verify the procedural controller geometry against the real Swift source: `reference/build_reference.py` compiles the lifted `getLines`/`getPolys`/`getBoundingBox` and matches the Python reference on 2,966 combinations (729 shape/orientation/grain × 2 sizes × 2 device classes, plus 25 shipped tuples × 2 scene sizes).
- [x] Add `--check` modes and manifest checksums (`presetSetChecksum`, per-source SHA-256) to every generator.
- [x] Add the export generator and document how to refresh the manifest and game JSON files from source lists.

## Outstanding

- [ ] Verify the decoder against the app with golden input/output pairs produced by a running build. The Swift harness covers geometry only; it does not run the app.
- [ ] Implement a framework-neutral runtime model and the `applyModifications` conversions in `mapping-spec.md`.
- [ ] Build per-game golden tests for all 153 exports; include malformed and unsupported genome cases.
- [ ] Compare spawn coordinates, rates, score outcomes, timing, collisions, and controller placement with the iOS app. The controller bounding box uses the original `gridSize` even when `getGridDrawing` raised it during the degenerate-segment retry; decide whether the port reproduces that or corrects it.
- [ ] Add deterministic random injection and tests for selected radii and any randomized game behavior.
- [ ] Record intentional framework/physics differences and update `mapping-spec.md` when parity decisions are made.
- [ ] Run the app under `xcodebuild` on a machine with a full Xcode installation. This machine only has Command Line Tools, so the app itself cannot be built or screenshotted here.

## Known limitations to resolve while porting

- `backgroundPack` is encoded (0–17) but not read by the gameplay loader; only `backgroundChoice` and `backgroundShade` select a background. Reproduce the field but do not invent behavior for it.
- `backgroundChoice` selects from nine stems; the bundled `City*` backgrounds are not reachable through the load path and are listed under `unusedStems` in `resource-catalogs.json`.
- `character-controller-polygons.json` is legacy outline data. Runtime pack-2 collision uses the `characters.csv` hull and the `hulls/fat` polygons, and non-controller characters may use `hulls/slim`. Keep the legacy file for reference only.
- Pack 2 collision radius is half the rendered image width (`sceneWidth * gridSize/62 / 2`), not the polygon bound. Use both values; do not normalise one to the other.
- SFX bit order is least-significant-bit first: bounce, gain_points, lose_points, tap, win_game, lose_game, explode, lose_life. The `8-bit` pack's folder is `8bit` while its filenames use `8-bit_`.
- Character PDF lookup must be case-insensitive; several on-disk folders and filenames are lowercase while `characters.csv` is title-cased.

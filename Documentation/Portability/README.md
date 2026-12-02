# MPCGD preset game portability export

This directory is a portability handoff for the preset game data bundled by the app.

* `games/` contains one JSON file per game record (153 records total).
* `manifest.json` indexes each record, its original list and line, the SHA-256 of each source list, and a checksum of the whole preset set.
* `mapping-spec.md` documents the game-loading path and the load-time conversions.
* `bitmask-mapping.md` enumerates mask bits and distinguishes categorical flags from spatial coordinates.
* `controller-shape-pack.json` catalogs the nine procedural grid-controller shape families and their generation parameters; it names the pseudocode and reference implementation as normative.
* `character-controller-polygons.json` exports the bundled normalized character-controller outline polygons (legacy outline data; runtime collision uses the `characters.csv` hulls plus `hulls/fat` and `hulls/slim`).
* `character-collision.json` contains the 81 runtime collision hulls, fat/slim polygon sets, and bounds.
* `colour-tables.json` contains the per-character controller colours, the 142 named colours, and the nine grid-shade tables.
* `resource-catalogs.json` maps every background, music channel, ambiance track, and SFX event to its folder and filename.
* `controller-shapes.md` explains construction, coordinate transforms, and regeneration.
* `controller-shape-pseudocode.md` is the executable-level pseudocode for the nine procedural families and the packaging pipeline.
* `reference/controller_geometry.py` is a runnable Python implementation of that pseudocode; `reference/controller-golden.json` holds verified output for the shipped tuples.
* `export_controller_shapes.py` regenerates the controller-shape JSON exports.
* `export_presets.py` regenerates the game records and both controller maps.
* `export_assets.py` regenerates the collision, colour, and resource-catalog files.
* `controller-assets-map.json` maps every controller collection/choice to its resource or procedural family.
* `controller-assets-map.md` documents per-game controller resolution and why the selector is not a bitmask.
* `requirements.md` is the implementation brief for a different framework.
* `TODO.md` tracks remaining porting and verification work.

The eight input lists are the four packs returned by `GameHandler.getPackNames()` plus `StudyPack.txt`, `Generated Games.txt`, `StockForInspiration.txt`, and the root `Simple Games.txt`. The source lists are not modified.

## JSON shape

Each game record has its display name, source provenance, genome version, and the exact chromosome encoding consumed by `MPCGDGenome.decodeFromBase64`. The encoding is a custom base-64 integer/bit-field codec, **not** RFC 4648 text. `decodedFields` contains the versioned, named-field expansion; choice-coded scores and cluster sizes are expanded through their source lookup tables, while masks and index-valued fields remain integers. Preserve the exact encoding as the compatibility source of truth.

Records use `formatVersion: 2`. Controller character assets are identified only by `assetFolder` (immediate folder name under the character-icons resource directory) and `assetFilename` (basename including `.pdf`); no absolute or repository path is stored. `sourceFile` remains repository-relative provenance for the preset list. `decodeStatus` is `"decoded"` when the chromosome was decoded and round-tripped, or records the failure while still preserving the original string.

The conversion rules in `mapping-spec.md` are taken from the app's load path and apply after decoding. They are intentionally distinct from the per-game encoded payload.

## Regenerating and checking

Run these from anywhere; each script resolves paths relative to its own location. Each generator supports `--check`, which regenerates in memory and exits non-zero if any committed file differs, is missing, or is orphaned:

```sh
python3 Documentation/Portability/export_presets.py
python3 Documentation/Portability/export_controller_shapes.py
python3 Documentation/Portability/export_assets.py
python3 Documentation/Portability/reference/build_reference.py
# verify only
python3 Documentation/Portability/export_presets.py --check
python3 Documentation/Portability/export_controller_shapes.py --check
python3 Documentation/Portability/export_assets.py --check
python3 Documentation/Portability/reference/build_reference.py --check
```

`build_reference.py` compiles the geometry methods lifted from `Engine/GridGenerator.swift` with `swiftc` and compares them with the Python reference; it needs macOS and the Swift toolchain. Without `swiftc` it still checks the Python output against the committed fingerprints.

`manifest.json` uses `formatVersion: 3`. `supportingFiles` points at every companion document and catalog in this directory. `presetSetChecksum` is the SHA-256 of the ordered `[sourcePack, sourceLine, name, chromosome]` tuples, so it changes if any preset or its order changes. `sourceFileChecksums` hashes the raw bytes of the eight input lists. Neither checksum covers the repository's Swift files.

The exporter re-encodes every decoded chromosome and fails unless it reproduces the stored string byte-for-byte. That check catches field-width and lookup-table drift (the `gameDuration` table, for example, controls a 6-bit field; adding entries silently shifts `numLives` and `dayNightCycle`). Because a same-sized table edit is invisible to a round-trip, `verify_lookup_tables()` also parses `winningScores`, `gameDurations`, `spawnRates`, `sizeNums`, and `getScores()` out of `Engine/MPCGDGenome.swift` and compares them element by element before exporting. Every field is validated against the source, not just re-encoded. The exporter also rejects `controllerPack` values above 2, which the loader does not implement, and requires exactly 81 character rows.

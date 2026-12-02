# Preset controller selector → asset mapping

Every game JSON now includes `controllerAssetMapping`, resolved from its decoded controller fields. The shared `controller-assets-map.json` contains all 81 character choices and all nine procedural grid families. `export_presets.py` generates both the shared map and per-game mappings from the source CSV, project assets, and shape catalog.

## Important: packed genome vs. bitmask

The compact chromosome is a bit-packed encoding, but `controllerPack`, `controllerCollection`, and `controllerChoice` decode to **indices/enums**, not independent bit flags. Therefore there is no meaningful bit-by-bit controller mask → file map. Resolve the decoded tuple instead:

| `controllerPack` | `controllerCollection` | `controllerChoice` | Result |
|---:|---:|---:|---|
| 0 | ignored | ignored | No controller asset. |
| 1 | 0–8 | 0–8 | Procedural grid family from `controller-shape-pack.json`; `controllerChoice` is that family's orientation variant. It has no single image file. `gridGrain`, `gridSize`, and `gridReflection` finish the geometry selection. |
| 2 | 0–8 | 0–8 | Character PDF named by `assetFolder` + `assetFilename`. The collection and character indexes match rows in `Engine/CharacterIcons/characters.csv`. |

The table in `controller-assets-map.json` gives the complete mapping. `resourceLookupName` is the string passed to the app's PDF lookup. `assetFolder` is the immediate directory name under the character-icons resource directory exactly as it exists on disk (note that several are lowercase, e.g. `bugs`, `fruit`), and `assetFilename` is the basename including `.pdf`. Neither field contains a path; combine the two names under the character-icons resource directory. Because the CSV names are title-cased while some folders/files are lowercase, resource lookup must be case-insensitive (or use the exact two fields). `polygonOutlineKey` is populated only when the character has a matching entry in `ControllerPolygons.json`.

## Other encoded mask fields are not controller-asset selectors

Fields such as `whiteSizes`, `blueSizes`, spawn-position masks, score-zone masks, and `sfxBooleans` have their own behavior described in [`bitmask-mapping.md`](bitmask-mapping.md). They do not choose a controller PDF or procedural shape. For each mask bit, see that file; for each game's resolved controller selection, see its `controllerAssetMapping` property.

## Regeneration and validation

Run `python3 Documentation/Portability/export_presets.py` after changing the source game lists, character table, or asset files; add `--check` to verify the committed output without writing. The script resolves paths relative to itself, so the working directory does not matter. The exporter requires exactly one case-insensitive PDF basename under the matching character collection directory for each character-table row. It currently exports and validates all 153 game records and the 81 character PDF mappings.

For pack 1, the geometry itself is generated, not mapped to a file. The normative definition is [`controller-shape-pseudocode.md`](controller-shape-pseudocode.md), with [`reference/controller_geometry.py`](reference/controller_geometry.py) and [`reference/controller-golden.json`](reference/controller-golden.json) as the checked implementation and golden data.

Schema version 2 records assets only as an immediate folder name plus a filename (`assetFolder`, `assetFilename`); no filesystem path is exported. Version 1 used an absolute `pdfFile` / `assetFile` path and is not portable.

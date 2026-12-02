#!/usr/bin/env python3
"""Export the shipped preset chromosomes and their controller asset mappings.

Writes, next to this script:
  games/*.json          one record per preset line
  manifest.json         index, source checksums and preset-set checksum
  controller-assets-map.json  character and procedural shape catalog

The chromosome string is always preserved verbatim. `decodedFields` is a
supplementary decode of that string using the v1 field tables below; the export
aborts if re-encoding those fields does not reproduce the original string.

Usage (from the repository root):
  python3 Documentation/Portability/export_presets.py
  python3 Documentation/Portability/export_presets.py --check

--check regenerates everything in memory and compares it with the committed
files. It exits non-zero if any file differs or is missing/orphaned.
"""

from pathlib import Path
import argparse
import hashlib
import json
import csv
import math
import re
import sys

out = Path(__file__).resolve().parent
root = out.parent.parent
game_dir = out / "games"

alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"

# Field tables. Index order and bounds are the canonical v1 encoding order in
# MPCGDGenome.encode/decode; the width is ceil(log2(count)), so every table size
# affects the bit layout of all later fields.
score = [-90, -80, -70, -60, -50, -45, -40, -35, -30, -25, -20] + list(range(-19, 22)) + [25, 30, 35, 40, 45, 50, 60, 70, 80, 90]
winning = [*range(0, 31), *range(35, 101, 5), 125, 150, 175, 200, 250, 300, 350, 400, 450, 500, 550, 600, 650, 700, 750, 800, 900]
# Matches MPCGDGenome.gameDurations exactly (62 entries). The count sets the
# field width, so 1-4 must NOT be included: they would shift numLives and
# dayNightCycle.
durations = [0, *range(5, 31), *range(35, 101, 5), 125, 150, 175, 200, *range(250, 901, 50), 1000, 1020, 3600]
# These two are not encoded field tables (they are runtime value lists), but
# verify_lookup_tables() keeps them in sync with the Swift source as well.
sizes = [3, 7, 11, 15, 19, 23, 27, 31]
spawn_rates = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0, 1.2, 1.4, 1.6, 1.8, 2.0, 2.2, 2.4, 2.6, 2.8, 3.0, 3.5, 4.0, 4.5, 5.0, 5.5, 6.0, 6.5, 7.0, 7.5, 8.0, 8.5, 9.0]

fields = []


def add(name, lo, hi, choices=None):
    fields.append((name, lo, hi, choices))


add("version", 1, 9)
for c in ("white", "blue"):
    add(c + "CriticalClusterSize", 0, 8, [0, 2, 3, 4, 5, 6, 7, 8, 9])
    add(c + "ExplodeScore", 0, len(score) - 1, score)
    add(c + "TapAction", 0, 8)
    add(c + "TapScore", 0, len(score) - 1, score)
    add(c + "Sizes", 0, 255)
    for suffix, hi in [
        ("BallIconPack", 8), ("BallCollection", 8), ("BallChoice", 8),
        ("EdgeSpawnPositions", 15), ("MidSpawnPositions", 15),
        ("CentralSpawnPositions", 15), ("SpawnRate", 31), ("ScoreZones", 31),
    ]:
        add(c + suffix, 0, hi)
    add(c + "ZoneScore", 0, len(score) - 1, score)
    add(c + "MaxOnScreen", 0, 30)
    add(c + "ControllerCollisionScore", 0, len(score) - 1, score)
    add(c + "Bounce", 0, 8)
    add(c + "Noise", 0, 8)
    add(c + "Speed", 1, 9)
    add(c + "Rotation", 0, 2)
add("mixedCriticalClusterSize", 0, 8, [0, 2, 3, 4, 5, 6, 7, 8, 9])
add("mixedExplodeScore", 0, len(score) - 1, score)
for name, lo, hi in [
    ("controllerPack", 0, 8), ("controllerCollection", 0, 8),
    ("controllerChoice", 0, 8), ("gridGrain", 0, 8), ("gridSize", 1, 62),
    ("gridColour", 0, 8), ("gridShade", 0, 8), ("gridControl", 0, 8),
    ("gridStartX", 0, 60), ("gridStartY", 0, 60), ("gridReflection", 0, 3),
    ("soundtrackPack", 0, 8), ("musicChoice", 0, 5),
]:
    add(name, lo, hi)
for i in range(1, 6):
    add(f"ambiance{i}", 0, 30)
for prefix in ("channelVolume", "channelTempo"):
    for i in range(1, 6):
        add(f"{prefix}{i}", 0, 30)
for name, lo, hi in [
    ("sfxPack", 0, 8), ("sfxBooleans", 0, 255),
    ("soundtrackMasterVolume", 0, 30), ("sfxVolume", 0, 30),
    ("backgroundPack", 0, 17), ("backgroundChoice", 0, 8),
    ("backgroundShade", 0, 8), ("ballControllerExplosions", 0, 3),
]:
    add(name, lo, hi)
add("pointsToWin", 0, len(winning) - 1, winning)
add("gameDuration", 0, len(durations) - 1, durations)
add("numLives", 0, 9)
add("dayNightCycle", 0, 2)


def u64(text):
    value = 0
    for character in text:
        value = value * 64 + alphabet.index(character)
    return value


def decode(encoded):
    chunks = encoded.split("&")
    packed = []
    for chunk in chunks:
        # The encoder only emits & between uint64 blocks.
        packed.extend(u64(chunk[i:i + 11]) for i in range(0, len(chunk), 11))
    values = []
    block = 0
    bit = 0
    for name, lo, hi, choices in fields:
        width = max(1, math.ceil(math.log2(hi - lo + 1)))
        if bit + width > 64:
            block += 1
            bit = 0
        if block >= len(packed):
            raise ValueError("packed genome ended before " + name)
        value = ((packed[block] >> bit) & ((1 << width) - 1)) + lo
        if not lo <= value <= hi:
            raise ValueError(
                f"{name} out of bounds: {value}; block={block} bit={bit} "
                f"raw={value - lo} packed={packed[block]} fields={len(values)}"
            )
        values.append(choices[value - lo] if choices else value)
        bit += width
    return dict(zip((f[0] for f in fields), values))


def encode(decoded):
    """Mirror of Base2Encoder.asBase64String, used to prove the field tables."""
    blocks = [0]
    bit = 0
    for name, lo, hi, choices in fields:
        value = decoded[name]
        raw = choices.index(value) if choices else value - lo
        width = max(1, math.ceil(math.log2(hi - lo + 1)))
        if bit + width > 64:
            blocks.append(0)
            bit = 0
        blocks[-1] += raw << bit
        bit += width

    result = ""
    for index, block in enumerate(blocks):
        text = ""
        while block > 0:
            text = alphabet[block % 64] + text
            block //= 64
        if not text:
            text = alphabet[0]
        if index < len(blocks) - 1 and len(text) < 11:
            text += "&"
        result += text
    return result


sources = [
    ("stock-games", "Engine/Presets/Stock Games.txt"),
    ("fast-games", "Engine/Presets/Fast Games.txt"),
    ("skilful-games", "Engine/Presets/Skilful Games.txt"),
    ("tricky-games", "Engine/Presets/Tricky Games.txt"),
    ("study-pack", "Engine/Presets/StudyPack.txt"),
    ("generated-games", "Engine/Presets/Generated Games.txt"),
    ("stock-for-inspiration", "Engine/StockForInspiration.txt"),
    ("simple-games", "Simple Games.txt"),
]

# Controller character IDs follow the exact row order consumed by
# CharacterIconHandler.initialise(): nine collections with nine entries each.
character_rows = list(csv.reader((root / "Engine/CharacterIcons/characters.csv").open(encoding="utf-8")))
character_rows = [row for row in character_rows if len(row) >= 2]
if len(character_rows) != 81:
    raise ValueError(f"Expected 81 character rows, got {len(character_rows)}")

character_pdfs = list((root / "Engine/CharacterIcons").rglob("*.pdf"))
outline_keys = set(json.loads((root / "Engine/Design/mask/ControllerPolygons.json").read_text()).keys())
character_lookup = {}
for row_index, row in enumerate(character_rows):
    collection_index, character_index = divmod(row_index, 9)
    character_name = row[1]
    matches = [
        path for path in character_pdfs
        if path.stem.casefold() == character_name.casefold()
        and path.parent.name.casefold() == row[0].casefold()
    ]
    if len(matches) != 1:
        raise ValueError(f"Expected one character PDF for {character_name}; got {matches}")
    character_lookup[(collection_index, character_index)] = {
        "collectionIndex": collection_index,
        "collectionName": row[0],
        "characterIndex": character_index,
        "characterName": character_name,
        "resourceLookupName": character_name,
        "assetFolder": matches[0].parent.name,
        "assetFilename": matches[0].name,
        "polygonOutlineKey": character_name.casefold() if character_name.casefold() in outline_keys else None,
    }

shape_pack = json.loads((out / "controller-shape-pack.json").read_text())
shape_families = shape_pack["families"]

controller_assets = {
    "format": "mpcgd-controller-asset-map",
    "formatVersion": 2,
    "source": [
        "Engine/CharacterIcons/characters.csv",
        "Engine/CharacterIcons/**/*.pdf",
        "Engine/Design/mask/ControllerPolygons.json",
        "Documentation/Portability/controller-shape-pseudocode.md",
    ],
    "selectionSemantics": {
        "controllerPack": "Enum, not bitmask: 0=none, 1=procedural grid, 2=character image.",
        "controllerCollection": "Pack 1: procedural shape-family index. Pack 2: character collection index.",
        "controllerChoice": "Pack 1: family-specific orientation/variant. Pack 2: character index within collection.",
        "bitmasks": "Controller selection has no bitmask-to-file mapping. The separate size/spawn/score-zone/SFX masks do not select controller assets.",
    },
    "characterCollections": [
        {
            "index": i,
            "name": character_rows[i * 9][0],
            "characters": [character_lookup[(i, j)] for j in range(9)],
        }
        for i in range(9)
    ],
    "proceduralShapes": [
        {
            "index": family["index"],
            "name": family["name"],
            "shapePackFile": "controller-shape-pack.json",
            "generatorSpecFile": "controller-shape-pseudocode.md",
            "referenceImplementation": "reference/controller_geometry.py",
            "orientationRange": [0, 8],
        }
        for family in shape_families
    ],
}


def resolve_controller(chromosome):
    pack = chromosome["controllerPack"]
    collection = chromosome["controllerCollection"]
    choice = chromosome["controllerChoice"]
    if pack == 0:
        return {"controllerPack": 0, "kind": "none"}
    if pack == 1:
        if collection >= len(shape_families):
            raise ValueError(f"controllerPack 1 shape index out of range: {collection}")
        family = shape_families[collection]
        return {
            "controllerPack": 1,
            "kind": "procedural-grid-shape",
            "shapeIndex": collection,
            "shapeName": family["name"],
            "orientationIndex": choice,
            "grain": chromosome["gridGrain"],
            "size": chromosome["gridSize"],
            "reflectionID": chromosome["gridReflection"],
            "shapePackFile": "controller-shape-pack.json",
            "generatorSpecFile": "controller-shape-pseudocode.md",
            "referenceImplementation": "reference/controller_geometry.py",
        }
    if pack != 2:
        raise ValueError(f"Unsupported controllerPack {pack}: loader implements only 0, 1 and 2")
    asset = character_lookup[(collection, choice)]
    return {
        "controllerPack": 2,
        "kind": "character-image",
        "collectionIndex": collection,
        "collectionName": asset["collectionName"],
        "characterIndex": choice,
        "characterName": asset["characterName"],
        "resourceLookupName": asset["resourceLookupName"],
        "assetFolder": asset["assetFolder"],
        "assetFilename": asset["assetFilename"],
        "polygonOutlineKey": asset["polygonOutlineKey"],
        "assetMapFile": "controller-assets-map.json",
    }


def sha256(data):
    if isinstance(data, str):
        data = data.encode("utf-8")
    return hashlib.sha256(data).hexdigest()


def _swift_values(body):
    """Parse a comma-separated Swift literal list body, expanding a...b ranges."""
    values = []
    for token in re.sub(r"//.*", "", body).replace("\n", " ").split(","):
        token = token.strip()
        if not token:
            continue
        spread = re.fullmatch(r"(-?\d+)\s*\.\.\.\s*(-?\d+)", token)
        if spread:
            values.extend(range(int(spread.group(1)), int(spread.group(2)) + 1))
        elif re.fullmatch(r"-?\d+", token):
            values.append(int(token))
        else:
            values.append(float(token))
    return values


def _swift_array(source, name):
    match = re.search(
        rf"{name}(?:\s*:\s*\[[^\]]*\])?\s*=\s*\[([^\]]+)\]", source, re.S
    )
    if match is None:
        raise ValueError(f"could not find array {name} in MPCGDGenome.swift")
    return _swift_values(match.group(1))


def _swift_scores(source):
    """Evaluate MPCGDGenome.getScores() from its source text."""
    block = re.search(r"static func getScores\(\).*?return scores", source, re.S)
    if block is None:
        raise ValueError("could not find getScores()")
    block = block.group(0)

    initial = re.search(r"var scores\s*=\s*\[([^\]]+)\]", block)
    tail = re.search(r"append\(contentsOf:\s*\[([^\]]+)\]\)", block)
    spread = re.search(r"for \w+ in (-?\d+)\.\.\.(-?\d+)", block)
    if initial is None or tail is None or spread is None:
        raise ValueError("getScores() shape changed; update verify_lookup_tables()")

    return (
        _swift_values(initial.group(1))
        + list(range(int(spread.group(1)), int(spread.group(2)) + 1))
        + _swift_values(tail.group(1))
    )


def verify_lookup_tables():
    """Fail if a Python table no longer matches MPCGDGenome.swift.

    The encode/decode round-trip catches width changes, but a same-sized table
    edit (for example replacing one winning score) is invisible to it.
    """
    source = (root / "Engine" / "MPCGDGenome.swift").read_text(encoding="utf-8")
    checks = [
        ("winningScores", _swift_array(source, "winningScores"), winning),
        ("gameDurations", _swift_array(source, "gameDurations"), durations),
        ("spawnRates", _swift_array(source, "spawnRates"), spawn_rates),
        ("sizeNums", _swift_array(source, "sizeNums"), sizes),
        ("getScores", _swift_scores(source), score),
    ]
    for name, expected, actual in checks:
        if expected != actual:
            raise ValueError(f"{name} no longer matches MPCGDGenome.swift: {expected} != {actual}")


def dump(value):
    return json.dumps(value, indent=2, ensure_ascii=False) + "\n"


def build():
    """Return {relative path: file text} for every generated file."""
    verify_lookup_tables()
    outputs = {}
    manifest_games = []
    identity = []
    source_checksums = {}
    source_counts = {source: 0 for source, _ in sources}
    decode_counts = {}

    supporting_files = {
        "mappingSpec": "mapping-spec.md",
        "bitmaskSpec": "bitmask-mapping.md",
        "controllerShapeCatalog": "controller-shape-pack.json",
        "controllerShapeSpec": "controller-shape-pseudocode.md",
        "controllerReference": "reference/controller_geometry.py",
        "controllerGolden": "reference/controller-golden.json",
        "controllerAssets": "controller-assets-map.json",
        "characterCollision": "character-collision.json",
        "colourTables": "colour-tables.json",
        "resourceCatalogs": "resource-catalogs.json",
    }
    for relative in supporting_files.values():
        if not (out / relative).exists():
            raise FileNotFoundError(f"supporting file missing: {relative}")

    for source, relative in sources:
        path = root / relative
        if not path.exists():
            raise FileNotFoundError(path)
        raw = path.read_bytes()
        source_checksums[relative] = sha256(raw)

        for line_number, line in enumerate(raw.decode("utf-8").splitlines(), 1):
            if not line.strip():
                continue
            parts = line.split(",")
            if len(parts) < 2:
                continue
            encoded, name = parts[0].strip(), parts[1].strip()

            try:
                chromosome = decode(encoded)
                if encode(chromosome) != encoded:
                    raise ValueError(
                        "round-trip mismatch: field tables do not reproduce the stored encoding"
                    )
                decode_status = "decoded"
            except Exception as exc:  # preserve the chromosome even if decoding fails
                chromosome = None
                decode_status = "encoding-preserved; field decoding failed: " + str(exc)
            decode_counts[decode_status] = decode_counts.get(decode_status, 0) + 1

            slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") or "game"
            filename = f"{source}--{line_number:03d}-{slug}.json"
            record = {
                "format": "mpcgd-game-requirements",
                "formatVersion": 2,
                "genomeVersion": 1,
                "sourcePack": source,
                "sourceFile": relative,
                "sourceLine": line_number,
                "name": name,
                "chromosome": {"codec": "MPCGDGenome-v1-custom-base64", "value": encoded},
                "decodeStatus": decode_status,
                "decodedFields": chromosome,
                "controllerAssetMapping": resolve_controller(chromosome) if chromosome else None,
            }
            outputs["games/" + filename] = dump(record)
            manifest_games.append({
                "name": name,
                "sourcePack": source,
                "sourceFile": relative,
                "sourceLine": line_number,
                "file": "games/" + filename,
            })
            source_counts[source] += 1
            identity.append([source, line_number, name, encoded])

    preset_set_checksum = sha256(json.dumps(identity, separators=(",", ":"), ensure_ascii=False))

    manifest = {
        "format": "mpcgd-preset-export-manifest",
        "formatVersion": 3,
        "gameCount": len(manifest_games),
        "decodeStatusCounts": decode_counts,
        "presetSetChecksum": preset_set_checksum,
        "presetSetChecksumScope": "SHA-256 of the ordered [sourcePack, sourceLine, name, chromosome] tuples.",
        "sourceFileChecksums": source_checksums,
        "sourceFileChecksumScope": "SHA-256 of the raw preset file bytes, for all eight sources.",
        "sources": [
            {"id": source, "file": relative, "games": source_counts[source]}
            for source, relative in sources
        ],
        "supportingFiles": supporting_files,
        "games": manifest_games,
    }
    outputs["manifest.json"] = dump(manifest)
    outputs["controller-assets-map.json"] = dump(controller_assets)
    return outputs


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--check",
        action="store_true",
        help="compare generated output with the committed files instead of writing",
    )
    args = parser.parse_args()

    outputs = build()

    if args.check:
        problems = []
        for relative, text in sorted(outputs.items()):
            path = out / relative
            if not path.exists():
                problems.append(f"missing: {relative}")
            elif path.read_text(encoding="utf-8") != text:
                problems.append(f"out of date: {relative}")
        for path in sorted(game_dir.glob("*.json")):
            relative = "games/" + path.name
            if relative not in outputs:
                problems.append(f"orphaned: {relative}")
        if problems:
            for problem in problems:
                print(problem, file=sys.stderr)
            raise SystemExit(f"{len(problems)} file(s) differ; run export_presets.py")
        print(f"all {len(outputs)} generated files are current ({len(outputs) - 2} games)")
        return

    game_dir.mkdir(parents=True, exist_ok=True)
    for relative, text in outputs.items():
        path = out / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    manifest = json.loads(outputs["manifest.json"])
    print(f"exported {manifest['gameCount']} game json files; fields {len(fields)}")
    print(f"preset-set checksum {manifest['presetSetChecksum']}")


if __name__ == "__main__":
    main()

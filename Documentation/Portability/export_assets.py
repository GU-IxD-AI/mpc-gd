#!/usr/bin/env python3
"""Export resource catalogs the preset genome depends on but no JSON covered.

Generates three files next to this script:
  character-collision.json  runtime collision hulls and fat/slim polygon sets
  colour-tables.json        controller colours, named colours, grid shades
  resource-catalogs.json    backgrounds, music, ambiance and SFX identifier maps

Usage:
  python3 Documentation/Portability/export_assets.py
  python3 Documentation/Portability/export_assets.py --check

--check regenerates in memory and exits non-zero if the committed files differ.

Only plain names are exported (folder + filename). No filesystem paths.
"""

from pathlib import Path
import argparse
import csv
import json
import sys

OUT = Path(__file__).resolve().parent
ROOT = OUT.parent.parent
ICONS = ROOT / "Engine" / "CharacterIcons"
COLLISION = ICONS / "hulls"

# CharacterIconHandler.ballList: these skip fat/slim polygon loading and use a
# full 1x1 bounding box.
BALLS = {
    "Bee", "Ladybird", "Dandelion", "Earth", "Moon", "Sun", "Sunflower",
    "Baseball", "Basketball", "Beachball", "Soccer ball", "Tennis ball",
    "Volleyball", "Snowflake",
}

# MPCGDAudioPlayer.sfxPackNames, in index order. Folders use the same spelling.
SFX_PACKS = ["8-bit", "arcade", "cartoon", "drums", "farm", "glass", "magic", "space", "sport"]
# On-disk folder for each pack; only 8-bit differs from the pack name.
SFX_PACK_FOLDERS = ["8bit", "arcade", "cartoon", "drums", "farm", "glass", "magic", "space", "sport"]

# MPCGDSounds.sounds order. Bit i of sfxBooleans enables sounds[i] (LSB first).
SFX_EVENTS = ["bounce", "gain_points", "lose_points", "tap", "win_game", "lose_game", "explode", "lose_life"]

# MainScene.backgroundIDs, in backgroundChoice order.
BACKGROUND_STEMS = [
    "CivicBioDome", "HanamiLantern", "MaghrebZellige", "NavajoSandPainting",
    "NordicAurora", "OceanicTapa", "SaffronMonsoon", "YorubaIndigoGold",
    "AndeanWeave",
]

# MPCGDAudioPlayer.getAmbianceTrackNames, index = ambiance1..5 value (0 = off).
AMBIANCE_TRACKS = [
    "Off", "Birds", "Frogs", "Monkeys", "Owls", "Seagulls", "Sheep",
    "Bats", "Bees", "Cicadas", "Jungle", "Swarm", "Wings",
    "Chimes", "Drums", "Flute", "Guitar", "Khim", "Didge",
    "Copter", "Drone", "Plane", "Siren", "Traffic", "UFO",
    "Fire", "Rain", "Thunder", "Water", "Waves", "Wind",
]

# MPCGDGenome.getGridShades. Index 8 is the grayscale ramp.
GRID_SHADES = {
    0: ["Black", "DarkViolet", "DarkBlue", "DarkSlateGray", "DarkRed",
        "DarkGreen", "DarkSlateBlue", "DarkOrchid", "DarkMagenta"],
    1: ["AntiqueWhite", "LightGray", "LightBlue", "LightYellow", "LightPink",
        "LightGreen", "LightSalmon", "LightCyan", "LightSkyBlue"],
    2: ["Red", "Crimson", "Magenta", "IndianRed", "MediumVioletRed",
        "Maroon", "PaleVioletRed", "Salmon", "Tomato"],
    3: ["Orange", "DarkOrange", "FireBrick", "Brown", "Chocolate",
        "BurlyWood", "OrangeRed", "RosyBrown", "SandyBrown"],
    4: ["Yellow", "YellowGreen", "LightGoldenrodYellow", "Goldenrod",
        "GreenYellow", "LemonChiffon", "Cornsilk", "Gold", "PapayaWhip"],
    5: ["Green", "SpringGreen", "ForestGreen", "Cyan", "LawnGreen",
        "Olive", "OliveDrab", "Lime", "LightSeaGreen"],
    6: ["Blue", "BlueViolet", "DodgerBlue", "SkyBlue", "PowderBlue",
        "Navy", "Aquamarine", "RoyalBlue", "CornflowerBlue"],
    7: ["Indigo", "HotPink", "Lavender", "Plum", "Orchid",
        "DeepPink", "Purple", "Thistle", "BlueViolet"],
    8: [f"{g}" for g in ("0.1", "0.2", "0.3", "0.4", "0.5", "0.6", "0.7", "0.8", "0.9")],
}


def load_characters():
    rows = [r for r in csv.reader((ICONS / "characters.csv").open(encoding="utf-8")) if len(r) >= 2]
    if len(rows) != 81:
        raise ValueError(f"expected 81 character rows, got {len(rows)}")
    return rows


def parse_polygon_file(path):
    """Each CSV line is one polygon: x,y pairs. Mirrors addPolygonPathsAndBounds."""
    polygons = []
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        parts = line.split(",")
        points = []
        pos = 0
        # The source stops one short of the final component, so a trailing comma
        # is harmless and a truncated pair is ignored.
        while pos + 1 < len(parts) and pos < len(parts) - 1:
            try:
                points.append([float(parts[pos]), float(parts[pos + 1])])
            except ValueError:
                break
            pos += 2
        if points:
            polygons.append(points)
    return polygons


def bounds_of(polygons):
    xs = [p[0] for poly in polygons for p in poly]
    ys = [p[1] for poly in polygons for p in poly]
    return [min(xs), min(ys), max(xs) - min(xs), max(ys) - min(ys)]


OUTPUTS = {}


def emit(name, doc):
    OUTPUTS[name] = json.dumps(doc, indent=2, ensure_ascii=False) + "\n"


def export_collision(rows):
    characters = []
    for index, row in enumerate(rows):
        collection, name = row[0], row[1]
        values = row[2:]
        # CharacterIconHandler drops the final three points (six numbers) because
        # they repeat the start of the hull.
        usable = values[: max(0, len(values) - 6)]
        hull = []
        for pos in range(0, len(usable) - 1, 2):
            hull.append([float(usable[pos]), float(usable[pos + 1])])
        if not hull:
            raise ValueError(f"empty hull for {name}")

        entry = {
            "collectionIndex": index // 9,
            "collectionName": collection,
            "characterIndex": index % 9,
            "characterName": name,
            # Points live in a 0..~127 box centred on (64, 64).
            "hull": hull,
            "isBall": name in BALLS,
            "fatPolygons": None,
            "slimPolygons": None,
            "fatBounds": None,
            "hasSlim": False,
        }
        fat_path = COLLISION / "fat" / f"{name}-t100.csv"
        if not fat_path.exists():
            raise FileNotFoundError(fat_path)
        fat = parse_polygon_file(fat_path)
        entry["fatPolygons"] = fat
        # Balls short-circuit addPolygonPathsAndBounds with a full 1x1 box and no
        # polygon paths. The CSV is still exported as source data.
        entry["fatBounds"] = [0.0, 0.0, 1.0, 1.0] if name in BALLS else bounds_of(fat)
        entry["runtimePolygonSource"] = "none (ball)" if name in BALLS else "fatPolygons"

        slim_path = COLLISION / "slim" / f"{name}-polys.csv"
        if slim_path.exists():
            slim = parse_polygon_file(slim_path)
            entry["slimPolygons"] = slim
            entry["hasSlim"] = True
        elif name not in BALLS:
            raise FileNotFoundError(f"missing slim polygons for non-ball {name}")
        characters.append(entry)

    doc = {
        "format": "mpcgd-character-collision",
        "formatVersion": 1,
        "sources": [
            "Engine/CharacterIcons/characters.csv",
            "Engine/CharacterIcons/hulls/fat/*-t100.csv",
            "Engine/CharacterIcons/hulls/slim/*-polys.csv",
        ],
        "coordinateNotes": {
            "hull": "integer-ish 0..127 coordinates centred on (64,64)",
            "fatPolygons": "normalised 0..1 coordinates, origin bottom-left",
            "slimPolygons": "normalised 0..1 coordinates, origin bottom-left",
        },
        "transforms": {
            "hull": "x' = (x - 64) * radius / 64, y' = -(y - 64) * radius / 64",
            "fatPolygons": "x' = (x - 0.5) * radius * 2, y' = -(y - 0.5) * radius * 2",
            "slimPolygons": "same as fatPolygons",
            "ballBoundingBox": "full 1x1; balls skip polygon loading",
            "fatBounds": "[minX, minY, width, height] in normalised space",
        },
        "usageNotes": {
            "controllers": "controllerPack 2 uses fatPolygons plus fatBounds at typical radii; smaller radii fall back to the convex hull or a fixed circle (see physicsBodySelection)",
            "balls": "ballList entries always use a circle body (radius - 2) and a 1x1 bounding box, regardless of the polygon files",
            "slim": "slimPolygons are used for non-controller characters when the polygon branch is reached; controllers use fatPolygons",
        },
        "physicsBodySelection": {
            "note": "CharacterIconHandler.getPhysicsBody, evaluated in order. The radius argument is already the character's collision radius; polygon and hull branches shrink it by 2.",
            "branches": [
                "name in ballList: SKPhysicsBody(circleOfRadius: radius - 2)",
                "radius < 5: SKPhysicsBody(circleOfRadius: 4)",
                "radius <= 20: convex hull points, transformed with (h - 64) * (radius - 2)/64 and y negated",
                "otherwise: polygon points; slimPolygons when isController is false, fatPolygons when true; each point (p - 0.5) * (radius - 2) * 2 with y negated",
            ],
        },
        "characters": characters,
    }
    emit("character-collision.json", doc)
    return len(characters)


def parse_controller_colours():
    table = {}
    with (ROOT / "Engine" / "ControllerColours.csv").open(encoding="utf-8") as handle:
        for row in csv.reader(handle):
            if len(row) < 2 or not row[0].strip():
                continue
            colours = []
            for raw in row[1:]:
                if not raw.strip():
                    continue
                parts = raw.split(":")
                if len(parts) != 3:
                    raise ValueError(f"bad colour {raw!r} for {row[0]}")
                colours.append([int(p) for p in parts])
            table[row[0]] = colours
    return table


def parse_named_colours():
    table = {}
    with (ROOT / "Engine" / "NamedColours.csv").open(encoding="utf-8") as handle:
        for row in csv.reader(handle):
            if len(row) < 5 or not row[0].strip():
                continue
            table[row[0]] = [int(row[1]), int(row[2]), int(row[3]), int(row[4])]
    return table


def export_colours(character_rows):
    controller = parse_controller_colours()
    named = parse_named_colours()
    by_fold = {name.casefold(): rgba for name, rgba in named.items()}

    missing = [row[1] for row in character_rows if row[1] not in controller]
    if missing:
        raise ValueError(f"controller colours missing for: {missing}")

    shades = []
    for grid_colour, names in GRID_SHADES.items():
        resolved = []
        for shade_index, name in enumerate(names):
            if grid_colour == 8:
                grey = float(name)
                resolved.append({
                    "shade": shade_index,
                    "name": name,
                    "rgba": [round(grey * 255), round(grey * 255), round(grey * 255), 255],
                    "normalised": [grey, grey, grey, 1.0],
                })
            else:
                rgba = by_fold.get(name.casefold())
                if rgba is None:
                    raise ValueError(f"grid shade {name!r} not found in NamedColours.csv")
                resolved.append({
                    "shade": shade_index,
                    "name": name,
                    "rgba": rgba,
                    "normalised": [round(c / 255, 6) for c in rgba],
                })
        shades.append({"gridColour": grid_colour, "shades": resolved})

    doc = {
        "format": "mpcgd-colour-tables",
        "formatVersion": 1,
        "sources": ["Engine/ControllerColours.csv", "Engine/NamedColours.csv", "MPCGDGenome.getGridShades"],
        "controllerColours": {
            "note": "Per character, ordered most-frequent opaque colour first. Only the first is read at runtime (artImageColour, ball outline, explosions). Remaining entries are visual companions for ports.",
            "characters": [
                {"collectionName": row[0], "characterName": row[1], "colours": controller[row[1]]}
                for row in character_rows
            ],
        },
        "namedColours": [
            {"name": name, "rgba": rgba} for name, rgba in named.items()
        ],
        "gridShades": {
            "note": "gridColour 0-7 select named shades; gridColour 8 is a neutral grayscale ramp. gridShade indexes the nine entries.",
            "tables": shades,
        },
    }
    emit("colour-tables.json", doc)
    return len(controller), len(named)


def export_catalogs():
    backgrounds = []
    for index, stem in enumerate(BACKGROUND_STEMS):
        files = []
        for shade in range(9):
            filename = f"{stem}{shade}.pdf"
            if not (ROOT / "Engine" / "Backgrounds" / filename).exists():
                raise FileNotFoundError(filename)
            files.append(filename)
        backgrounds.append({"index": index, "stem": stem, "files": files})

    unused_backgrounds = sorted({
        p.stem[:-1]
        for p in (ROOT / "Engine" / "Backgrounds").glob("*.pdf")
        if p.stem[:-1] not in BACKGROUND_STEMS and p.stem[-1].isdigit()
    })

    music = []
    for choice in range(6):
        folder_name = f"track-{choice + 1}"
        folder = ROOT / "Engine" / "Music" / folder_name
        channels = []
        for channel in range(1, 6):
            filename = f"Music_{choice + 1}_{channel}.m4a"
            if not (folder / filename).exists():
                raise FileNotFoundError(f"{folder_name}/{filename}")
            channels.append({"channel": channel, "folder": folder_name, "filename": filename})
        music.append({"musicChoice": choice, "name": ["Mystery", "Journey", "Racer", "Trap", "Jangle", "Tink"][choice], "channels": channels})

    categories = ["animals", "insects", "music", "vehicles", "weather"]
    ambiance = []
    for index, name in enumerate(AMBIANCE_TRACKS):
        if index == 0:
            ambiance.append({"index": 0, "name": "Off", "folder": None, "filename": None})
            continue
        found = None
        for category in categories:
            candidate = ROOT / "Engine" / "Music" / "ambiance" / category / f"{name}.m4a"
            if candidate.exists():
                found = (category, candidate.name)
                break
        if found is None:
            raise FileNotFoundError(f"ambiance {name}")
        ambiance.append({"index": index, "name": name, "folder": found[0], "filename": found[1]})

    sfx = []
    for pack_index, pack in enumerate(SFX_PACKS):
        folder_name = SFX_PACK_FOLDERS[pack_index]
        folder = ROOT / "Engine" / "Music" / "sfx" / folder_name
        events = []
        for bit, event in enumerate(SFX_EVENTS):
            filename = f"{pack}_{event}.aiff"
            if not (folder / filename).exists():
                raise FileNotFoundError(f"sfx/{folder_name}/{filename}")
            events.append({"bit": bit, "event": event, "folder": folder_name, "filename": filename})
        sfx.append({"sfxPack": pack_index, "name": pack, "events": events})

    doc = {
        "format": "mpcgd-resource-catalogs",
        "formatVersion": 1,
        "sources": [
            "Engine/Backgrounds/*.pdf",
            "MainScene.backgroundIDs",
            "Engine/Music/track-*",
            "Engine/Music/ambiance/*",
            "Engine/Music/sfx/*",
            "MPCGDAudioPlayer",
        ],
        "backgrounds": {
            "note": "backgroundChoice indexes backgrounds; backgroundShade indexes files. dayNightCycle == 0 uses backgroundShade statically. dayNightCycle == 1 starts at shade 0 then cycles 1..8; dayNightCycle == 2 starts at shade 0 then cycles 1..8,7..0. backgroundPack is encoded in the genome but not read by the gameplay loader.",
            "backgroundPackConsumed": False,
            "choices": backgrounds,
            "unusedStems": unused_backgrounds,
        },
        "soundtrack": {
            "note": "soundtrackPack: 0 = silent, 1 = music, 2 = ambiance. For music, musicChoice picks the track and channels 1-5 pick files. For ambiance, ambiance1..5 index the ambiance table (0 = off).",
            "packs": [
                {"soundtrackPack": 0, "kind": "silent"},
                {"soundtrackPack": 1, "kind": "music", "tracks": music},
                {"soundtrackPack": 2, "kind": "ambiance", "tracks": ambiance},
            ],
        },
        "sfx": {
            "note": "sfxPack selects the folder. Bit i of sfxBooleans (LSB first) enables events[i]. Volumes: soundtrackMasterVolume/30, sfxVolume/63, channelVolume/30 for music and /61 for ambiance as written in the source.",
            "packs": sfx,
        },
    }
    emit("resource-catalogs.json", doc)
    return len(backgrounds), len(music), len(ambiance), len(sfx)


def main():
    parser = argparse.ArgumentParser(description="Export MPCGD resource catalogs.")
    parser.add_argument(
        "--check",
        action="store_true",
        help="compare generated output with the committed files instead of writing",
    )
    args = parser.parse_args()

    rows = load_characters()
    characters = export_collision(rows)
    controller_count, named_count = export_colours(rows)
    backgrounds, music, ambiance, sfx = export_catalogs()

    if args.check:
        problems = [
            name for name in sorted(OUTPUTS)
            if not (OUT / name).exists()
            or (OUT / name).read_text(encoding="utf-8") != OUTPUTS[name]
        ]
        if problems:
            for name in problems:
                print(f"out of date: {name}", file=sys.stderr)
            raise SystemExit(f"{len(problems)} file(s) differ; run export_assets.py")
        print(f"all {len(OUTPUTS)} resource catalogs are current")
        return

    for name, text in OUTPUTS.items():
        (OUT / name).write_text(text, encoding="utf-8")

    print(f"character-collision.json: {characters} characters")
    print(f"colour-tables.json: {controller_count} controller colours, {named_count} named colours")
    print(f"resource-catalogs.json: {backgrounds} backgrounds, {music} music tracks, {ambiance} ambiance entries, {sfx} SFX packs")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Export controller-shape catalogs and source polygon data.

Usage:
  python3 Documentation/Portability/export_controller_shapes.py
  python3 Documentation/Portability/export_controller_shapes.py --check

--check regenerates in memory and exits non-zero if the committed files differ.
"""
import argparse
import json
import sys
from pathlib import Path

out = Path(__file__).resolve().parent
root = out.parent.parent

families = [
    ("Rectangle", "getSquareLines", "getSquarePolys", "Outer rectangular boundary; orientations remove or split selected sides, create inset rectangles, or corner containers. Grain controls inset/segment spacing."),
    ("Circular", "getCircularLines", "getCircularPolys", "Regular polygon/circle approximation. Orientation selects outline, alternating spokes, wedges, hub/ring structures, or triangular sectors; grain controls segment count."),
    ("Bins", "getBinLines", "getBinPolys", "Parallel partitions in a square bin area. Orientation chooses axis and boundary/midline combinations; grain controls partition count. No filled physics polygons."),
    ("Pachinko", "getPachinkoLines", "getPachinkoPolys", "Staggered cell lattice. Orientation selects cell edges, diamonds, crosses, diagonals, octagons, or chevrons; grain controls cell density."),
    ("Blocks", "getStepLines", "getStepPolys", "Repeated stepped blocks with a height profile. Orientation selects horizontal/vertical placement and filled variants; grain controls number and height of steps."),
    ("ZigZag", "getZigZagLines", "getZigZagPolys", "Repeated in/out zigzag or maze-like bands. Orientation selects axis, phase, and band arrangement; grain controls zig count. No filled physics polygons."),
    ("Maze", "getMazeLines", "getMazePolys", "Orientation-specific maze constructions: repeated zig paths, winding path, hole grids, octagon fields, diagonal partitions, or triangular divisions. Grain controls density/spacing."),
    ("Dividers", "getSegregationLines", "getSegregationPolys", "Partitions that separate the play area, with optional gaps, central openings, rings, spokes, and branches. Grain adjusts gaps/offsets. No filled physics polygons."),
    ("Containers", "getContainerLines", "getContainerPolys", "Open-top container outlines including glass, bowl, funnel, bottle, and related forms. Grain changes wall angle, opening, or curve resolution. No filled physics polygons."),
]

pack = {
    "format": "mpcgd-controller-shape-pack",
    "formatVersion": 2,
    "source": "Engine/GridGenerator.swift",
    "normativeSource": {
        "note": "This file is a catalog. The normative generator is controller-shape-pseudocode.md, verified against the compiled Swift source.",
        "generatorSpec": "controller-shape-pseudocode.md",
        "sections": "4 (packaging pipeline) and 8 (family generators)",
        "referenceImplementation": "reference/controller_geometry.py",
        "goldenData": "reference/controller-golden.json",
        "verification": "reference/build_reference.py lifts getLines/getPolys/getBoundingBox from Engine/GridGenerator.swift, compiles them with swiftc, and compares against the Python reference for 729 shape/orientation/grain combinations at two sizes and both device classes, plus the 25 shipped tuples. If this catalog disagrees with the pseudocode or reference, the pseudocode/reference wins.",
    },
    "geometryModel": "procedural-normalized-2d",
    "parameters": {
        "controllerPack": {"grid": 1, "characterImage": 2, "none": 0},
        "shape": {"min": 0, "max": 8, "meaning": "family index"},
        "orientation": {"min": 0, "max": 8, "meaning": "family-specific construction variant; not a generic rotation"},
        "grain": {"min": 0, "max": 8, "meaning": "family/orientation-specific complexity or spacing"},
        "size": {"min": 1, "max": 62, "meaning": "controller scale in sixty-seconds of the normalized viewport"},
        "reflectionID": {"min": 0, "max": 3, "meaning": "post-generation orientation/reflection"},
    },
    "coordinateSystem": {
        "baseBounds": [0, 0, 1, 1],
        "origin": "bottom-left in SpriteKit scene coordinates",
        "normalization": "family generators produce unit-square coordinates; some call stretchLines/stretchPolys to fit the selected screen aspect ratio",
        "sizeTransform": "scale=size/62; margin=(1-scale)/2; x'=margin+x*scale; y'=margin+y*scale",
        "sceneTransform": "xScene=x'*sceneWidth; yScene=y'*sceneHeight",
        "deviceAspectVariants": {"iPhone": "y'=y*(9/16)+(1-9/16)/2", "iPad": "y'=y*(3/4)+(1-3/4)/2"},
        "additionalDrawingAdjustment": "getGridDrawing adds 2 scene points to line x coordinates; iPhone-simulated-as-iPad scales drawing y by 3/4",
    },
    "families": [
        {"index": i, "name": name, "lineGenerator": lines, "convexPolygonGenerator": polys,
         "orientationRange": [0, 8], "grainRange": [0, 8], "constructionSummary": summary}
        for i, (name, lines, polys, summary) in enumerate(families)
    ],
    "constructionPipeline": [
        "Select the family by controllerCollection (shape index) and construction variant by controllerChoice (orientation).",
        "Generate normalized line segments and convex fill/physics polygons using the family's line/polygon generator and grain.",
        "Apply the family-specific aspect-ratio stretch where the source generator does so.",
        "Apply size scale=size/62 and center the resulting geometry with margin=(1-scale)/2.",
        "In the running scene, multiply normalized x/y by scene width/height; use segments as walls and polygons as convex physics/fill shapes.",
        "Apply gridReflection as a separate post-generation orientation operation.",
    ],
    "sourceHelpers": ["stretchLines", "stretchPolys", "getRect", "getRectPoly", "getDiamond", "getOctagon", "getSplitLines", "getPath", "centreLinesVertically", "centrePolysVertically"],
    "characterOutlineFile": "character-controller-polygons.json",
}

raw = json.loads((root / "Engine" / "Design" / "mask" / "ControllerPolygons.json").read_text())
outlines = {
    "format": "mpcgd-character-controller-polygons",
    "formatVersion": 1,
    "source": "Engine/Design/mask/ControllerPolygons.json",
    "coordinateSystem": "normalized character-relative coordinates; preserve point order and polygon grouping",
    "usage": "These outline polygons are distinct from the nine procedural grid families. Match each key to its controller/character resource; do not apply the grid-family orientation or grain rules to these paths.",
    "characters": raw,
}

outputs = {
    "controller-shape-pack.json": json.dumps(pack, indent=2, ensure_ascii=False) + "\n",
    "character-controller-polygons.json": json.dumps(outlines, indent=2, ensure_ascii=False) + "\n",
}


def main():
    parser = argparse.ArgumentParser(description="Export controller-shape catalogs.")
    parser.add_argument(
        "--check",
        action="store_true",
        help="compare generated output with the committed files instead of writing",
    )
    args = parser.parse_args()

    if args.check:
        problems = [
            name for name, text in outputs.items()
            if not (out / name).exists() or (out / name).read_text(encoding="utf-8") != text
        ]
        if problems:
            for name in problems:
                print(f"out of date: {name}", file=sys.stderr)
            raise SystemExit(f"{len(problems)} file(s) differ; run export_controller_shapes.py")
        print(f"all {len(outputs)} controller files are current")
        return

    for name, text in outputs.items():
        (out / name).write_text(text, encoding="utf-8")
    print(f"Exported {len(families)} procedural families and {len(raw)} character outline sets")


if __name__ == "__main__":
    main()

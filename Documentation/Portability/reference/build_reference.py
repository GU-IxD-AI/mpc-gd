#!/usr/bin/env python3
"""Verify the Python controller reference against the real Swift generators.

The geometry methods are lifted verbatim from Engine/GridGenerator.swift, built
with swiftc on macOS, and compared with reference/controller_geometry.py for
every shape, orientation and grain. The 25 tuples actually used by shipped
presets are written out in full as controller-golden.json.

Usage (from the repository root):
  python3 Documentation/Portability/reference/build_reference.py
  python3 Documentation/Portability/reference/build_reference.py --check

--check rebuilds and compares against the committed golden file; it exits
non-zero if anything moved. If swiftc is unavailable, the Python output is
still checked against the golden fingerprints.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent
ROOT = OUT.parent.parent
GRID = ROOT / "Engine" / "GridGenerator.swift"
GOLDEN = HERE / "controller-golden.json"

sys.path.insert(0, str(HERE))
import controller_geometry as ref  # noqa: E402

TOLERANCE = 1e-9


def extract_swift(tmp: Path) -> Path:
    source = GRID.read_text(encoding="utf-8").splitlines()

    def find(prefix, start=0):
        return next(i for i, line in enumerate(source) if line.startswith(prefix) and i >= start)

    # getGridIcon and the UIImage drawing code are skipped; only geometry and
    # the bounding-box helper are needed. getScreenSizeForButton relies on UIKit
    # operators, so it is stubbed below.
    bbox_start = find("    func getBoundingBox(")
    lines_start = find("    func getLines(")
    class_end = max(i for i, line in enumerate(source) if line.strip() == "}")

    geometry = "\n".join(
        source[bbox_start:lines_start]
        + source[lines_start:class_end]
    )

    enum_start = find("enum Direction")
    enum_end = next(i for i in range(enum_start, len(source)) if source[i].strip() == "}")
    direction = "\n".join(source[enum_start:enum_end + 1])

    body = f"""import Foundation
import CoreGraphics

struct DeviceType {{ static var simulationIs: SimDevice = .iPhone }}
enum SimDevice {{ case iPhone, iPad }}

struct CharacterIconHandler {{
    static func getCharacterBoundingBox(radius: CGFloat, collectionNum: Int, characterNum: Int, centreOffset: CGPoint) -> CGRect {{ return .zero }}
}}

{direction}

class GridGenerator {{

{geometry}
}}

extension GridGenerator {{
    static func getScreenSizeForButton(_ buttonSize: CGSize) -> CGSize {{ return buttonSize }}
}}
"""
    (tmp / "GridGeometry.swift").write_text(body, encoding="utf-8")

    main = """import Foundation
import CoreGraphics

func num(_ v: CGFloat) -> String {
    if v == v.rounded() { return String(Int(v)) }
    return String(Double(v))
}

let gen = GridGenerator()
while let line = readLine() {
    let f = line.split(separator: " ").map { Int($0)! }
    let shape = f[0], orientation = f[1], grain = f[2], size = f[3]
    let reflection = f[4], sceneW = f[5], sceneH = f[6]
    DeviceType.simulationIs = f[7] == 1 ? .iPad : .iPhone

    let lines = gen.getLines(controllerPack: 1, shape: shape, orientation: orientation, grain: grain, size: size)
    let polys = gen.getPolys(controllerPack: 1, shape: shape, orientation: orientation, grain: grain, size: size)
    let bb = gen.getBoundingBox(CGSize(width: Double(sceneW) * 0.5, height: Double(sceneH) * 0.5),
                               controllerPack: 1, shape: shape, orientation: orientation,
                               grain: grain, size: size, reflectionID: reflection, useIconSize: true)

    var lparts: [String] = []
    for (p, q) in lines { lparts.append("[[\\(num(p.x)),\\(num(p.y))],[\\(num(q.x)),\\(num(q.y))]]") }
    var pparts: [String] = []
    for poly in polys { pparts.append("[" + poly.map { "[\\(num($0.x)),\\(num($0.y))]" }.joined(separator: ",") + "]") }
    let bbox = "[\\(num(bb.minX)),\\(num(bb.minY)),\\(num(bb.width)),\\(num(bb.height))]"
    print("{\\"lines\\":[" + lparts.joined(separator: ",") + "],\\"polys\\":[" + pparts.joined(separator: ",") + "],\\"bbox\\":" + bbox + "}")
}
"""
    (tmp / "main.swift").write_text(main, encoding="utf-8")
    return tmp


def compile_swift(tmp: Path) -> Path:
    binary = tmp / "geometry"
    result = subprocess.run(
        ["swiftc", "-O", "-o", str(binary), str(tmp / "GridGeometry.swift"), str(tmp / "main.swift")],
        capture_output=True, text=True,
    )
    if result.returncode != 0:
        raise RuntimeError("swiftc failed:\n" + result.stderr[-4000:])
    return binary


def run_swift(binary: Path, queries):
    payload = "".join(
        f"{s} {o} {g} {size} {refl} {sw} {sh} {1 if ipad else 0}\n"
        for s, o, g, size, refl, sw, sh, ipad in queries
    )
    result = subprocess.run([str(binary)], input=payload, capture_output=True, text=True)
    if result.returncode != 0:
        raise RuntimeError("geometry harness failed:\n" + result.stderr[-2000:])
    rows = [json.loads(line) for line in result.stdout.splitlines() if line.strip()]
    if len(rows) != len(queries):
        raise RuntimeError(f"expected {len(queries)} results, got {len(rows)}")
    return rows


def compare(python, swift, label):
    problems = []

    def close(a, b):
        return math.isclose(a, b, rel_tol=TOLERANCE, abs_tol=TOLERANCE)

    if len(python["lines"]) != len(swift["lines"]):
        return [f"{label}: line count {len(python['lines'])} != {len(swift['lines'])}"]
    if len(python["polys"]) != len(swift["polys"]):
        return [f"{label}: poly count {len(python['polys'])} != {len(swift['polys'])}"]

    for i, (pl, sl) in enumerate(zip(python["lines"], swift["lines"])):
        for j in (0, 1):
            for k in (0, 1):
                if not close(pl[j][k], sl[j][k]):
                    problems.append(f"{label}: line {i} point {j} axis {k}: {pl[j][k]} != {sl[j][k]}")
                    break
            if problems:
                break
        if problems:
            break

    for i, (pp, sp) in enumerate(zip(python["polys"], swift["polys"])):
        if len(pp) != len(sp):
            problems.append(f"{label}: polygon {i} has {len(pp)} points, Swift {len(sp)}")
            break
        for j, (a, b) in enumerate(zip(pp, sp)):
            if not (close(a[0], b[0]) and close(a[1], b[1])):
                problems.append(f"{label}: polygon {i} point {j}: {a} != {b}")
                break
        if problems:
            break

    for name, index in (("x", 0), ("y", 1), ("w", 2), ("h", 3)):
        if not close(python["bbox"][index], swift["bbox"][index]):
            problems.append(f"{label}: bbox {name}: {python['bbox'][index]} != {swift['bbox'][index]}")
            break
    return problems


def python_result(query):
    shape, orientation, grain, size, reflection, scene_w, scene_h, ipad = query
    return {
        "lines": [[list(a), list(b)] for a, b in ref.get_lines(shape, orientation, grain, size, ipad)],
        "polys": [[list(p) for p in poly] for poly in ref.get_polys(shape, orientation, grain, size, ipad)],
        "bbox": list(ref.get_bounding_box(shape, orientation, grain, size, reflection, (scene_w * 0.5, scene_h * 0.5), ipad)),
    }


def canonical(value):
    return json.dumps(value, separators=(",", ":"), sort_keys=True)


def fingerprint(result):
    def clean(point):
        return [f"{coord:.10f}" for coord in point]

    payload = {
        "lines": [[clean(a), clean(b)] for a, b in result["lines"]],
        "polys": [[clean(p) for p in poly] for poly in result["polys"]],
    }
    return hashlib.sha256(canonical(payload).encode()).hexdigest()


def shipped_tuples():
    manifest = json.loads((OUT / "manifest.json").read_text(encoding="utf-8"))
    tuples = set()
    for entry in manifest["games"]:
        record = json.loads((OUT / entry["file"]).read_text(encoding="utf-8"))
        fields = record["decodedFields"]
        if fields["controllerPack"] != 1:
            continue
        tuples.add((fields["controllerCollection"], fields["controllerChoice"],
                    fields["gridGrain"], fields["gridSize"], fields["gridReflection"]))
    return sorted(tuples)


def build_golden(swift_rows, queries):
    shipped = shipped_tuples()
    lookup = {tuple(q): row for q, row in zip(queries, swift_rows)}
    entries = []
    for shape, orientation, grain, size, reflection in shipped:
        scene_w, scene_h = 320, 568
        query = (shape, orientation, grain, size, reflection, scene_w, scene_h, False)
        row = lookup[query]
        entries.append({
            "shape": shape,
            "orientation": orientation,
            "grain": grain,
            "size": size,
            "reflection": reflection,
            "scene": [scene_w, scene_h],
            "lines": row["lines"],
            "polys": row["polys"],
            "bbox": row["bbox"],
        })

    fingerprints = []
    for shape in range(9):
        for orientation in range(9):
            for grain in range(9):
                result = python_result((shape, orientation, grain, 61, 0, 320, 568, False))
                fingerprints.append({
                    "shape": shape,
                    "orientation": orientation,
                    "grain": grain,
                    "size": 61,
                    "sha256": fingerprint(result),
                })

    return {
        "format": "mpcgd-controller-golden",
        "formatVersion": 1,
        "source": "Engine/GridGenerator.swift",
        "generatedBy": "Documentation/Portability/reference/build_reference.py",
        "note": "Geometry after the gridSize transform. The Python reference in controller_geometry.py is asserted equal to the extracted Swift source for all 729 shape/orientation/grain combinations; fingerprints cover that matrix at size 61 on iPhone. Shipped tuples are the presets' actual controller settings.",
        "shipped": entries,
        "fingerprints": fingerprints,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="compare with the committed golden file")
    args = parser.parse_args()

    if shutil.which("swiftc") is None:
        print("swiftc not found; skipping the Swift cross-check", file=sys.stderr)
        if not GOLDEN.exists():
            raise SystemExit("no golden file to check against")
        golden = json.loads(GOLDEN.read_text(encoding="utf-8"))
        bad = []
        for item in golden["fingerprints"]:
            result = python_result((item["shape"], item["orientation"], item["grain"], item["size"], 0, 320, 568, False))
            if fingerprint(result) != item["sha256"]:
                bad.append((item["shape"], item["orientation"], item["grain"]))
        for item in golden["shipped"]:
            result = python_result((
                item["shape"], item["orientation"], item["grain"], item["size"],
                item["reflection"], item["scene"][0], item["scene"][1], False,
            ))
            if fingerprint(result) != fingerprint({"lines": item["lines"], "polys": item["polys"]}):
                bad.append((item["shape"], item["orientation"], item["grain"], "shipped"))
            for name, index in (("x", 0), ("y", 1), ("w", 2), ("h", 3)):
                if not math.isclose(result["bbox"][index], item["bbox"][index], rel_tol=TOLERANCE, abs_tol=TOLERANCE):
                    bad.append((item["shape"], item["orientation"], item["grain"], f"bbox {name}"))
        checked = len(golden["fingerprints"]) + len(golden["shipped"])
        print(f"Python golden check: {checked - len(bad)}/{checked} entries match")
        raise SystemExit(1 if bad else 0)

    with tempfile.TemporaryDirectory(prefix="mpcgd-geometry-") as tmp_name:
        tmp = Path(tmp_name)
        extract_swift(tmp)
        binary = compile_swift(tmp)

        queries = []
        for shape in range(9):
            for orientation in range(9):
                for grain in range(9):
                    for size in (5, 61):
                        for ipad in (False, True):
                            queries.append((shape, orientation, grain, size, 0, 320, 568, ipad))
        for shape, orientation, grain, size, reflection in shipped_tuples():
            queries.append((shape, orientation, grain, size, reflection, 320, 568, False))
            queries.append((shape, orientation, grain, size, reflection, 384, 512, False))

        swift_rows = run_swift(binary, queries)

    failures = []
    for query, swift in zip(queries, swift_rows):
        python = python_result(query)
        label = f"shape={query[0]} orientation={query[1]} grain={query[2]} size={query[3]} ipad={query[7]}"
        failures.extend(compare(python, swift, label))
        if len(failures) > 10:
            break

    checked = len(queries) - len(failures)
    print(f"Swift cross-check: {checked}/{len(queries)} combinations match")

    if failures:
        for failure in failures[:10]:
            print("  " + failure, file=sys.stderr)
        raise SystemExit(1)

    golden = build_golden(swift_rows, queries)
    text = json.dumps(golden, indent=2, ensure_ascii=False) + "\n"

    if args.check:
        if not GOLDEN.exists():
            raise SystemExit("golden file missing; run without --check first")
        current = GOLDEN.read_text(encoding="utf-8")
        if current != text:
            raise SystemExit("controller-golden.json is out of date; regenerate it")
        print(f"golden file is current ({len(golden['shipped'])} shipped tuples, {len(golden['fingerprints'])} fingerprints)")
    else:
        GOLDEN.write_text(text, encoding="utf-8")
        print(f"wrote {GOLDEN.relative_to(ROOT)} ({len(golden['shipped'])} shipped tuples, {len(golden['fingerprints'])} fingerprints)")


if __name__ == "__main__":
    main()

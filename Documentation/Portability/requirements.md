# Requirements: portable preset-game loader

## Goal

Implement an equivalent loader in another language/framework using the exported game records, with no dependency on Swift, SpriteKit, Core Data, or the original app runtime.

## Functional requirements

1. Read `manifest.json` and individual game JSON files; retain source pack, source line, display name, genome version, and exact chromosome encoding.
2. Decode the app's custom `MPCGDGenome` v1 bitstream exactly, including the 64-character alphabet, integer packing, `&` boundaries, field order, range offsets, and choice-index tables. Standard Base64 APIs are not compatible.
3. Reject unsupported versions, truncation, invalid digits, overflows, out-of-range values, or trailing data with useful diagnostics; never silently substitute defaults for a corrupt preset.
4. Convert the compact genome into a canonical, framework-neutral runtime model and reproduce the load-time semantics in `mapping-spec.md`.
5. Interpret spatial units as scene points and derive spawn/controller coordinates from the target scene dimensions and aspect-ratio policy.
6. Keep asset identifiers separate from asset files. Provide resource lookup tables or documented replacements for ball icons, backgrounds, controllers, music, ambiance, and sound effects.
7. Keep game mechanics independent of rendering/audio APIs. Supply adapters for physics, drawing, UI, audio, and persistence.
8. Make deterministic testing possible by injecting a random source for random radius selection and other randomized runtime behavior.

## Compatibility and data integrity

* Preserve all exported encodings byte-for-byte and do not rewrite the source text lists.
* Exports are data interchange records, not a guarantee that the source assets are present in a different framework.
* `decodedFields` is provided as a convenience, but `chromosome.value` remains the source of truth. A destination should implement and test the v1 codec before treating exported fields as an interchange contract.
* Do not infer hidden/private configuration values. Public defaults and actual load-time code are the compatibility contract.
* Document any intentional differences in physics engine behavior, coordinate origin, timing, randomization, or device scaling.

## Acceptance criteria

* All 153 manifest records resolve to one file, and each file's metadata matches its manifest entry.
* Every supported input genome decodes with version 1 and exactly the expected number of fields; re-encoding reproduces the original encoding (or a documented canonical equivalent).
* Golden tests cover all game records, especially masks, zero values, maximum indices, multi-block encodings, scores, durations, and screen-edge spawning.
* On at least two aspect ratios, spawn and controller coordinates match the source calculations within 1 scene point.
* Unit tests verify size masks → radius choices, spawn-rate values, speed → attraction, rotation and collision modes, score/end conditions, and sound bitmasks.
* A rendered/played comparison is performed where equivalent assets and physics are available; discrepancies are recorded.

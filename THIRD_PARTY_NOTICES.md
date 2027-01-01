# Third-party notices

## Furniture, window and street kit

The models in `addons/foundation/city/kit/` come from the project's ArtBench workspace. Each `<period>.res` and `<period>.json` packs the world kit and exterior kit exported with its Workshop generator; the five `.gltf` files in `source/` are single models from the same workspace, packed into `single.res`. The patterns in `addons/foundation/city/pixel/` are drawn by `pixel.gd`, also from the Workshop.

## Character and Marionette

`addons/marionette/` and the model, texture and poses in `demo/character/` come from LVLR Studios' own Marionette project. That project has no licence file, and does not say who made the model.

## Silkscreen

Signs and on-screen text use `addons/foundation/city/pixel/Silkscreen-Regular.ttf`, Copyright 2001 The Silkscreen Project Authors, under the SIL Open Font License 1.1 (`OFL.txt` beside it).

## Typefaces of the signs

The words on signs are drawn from the typefaces in `addons/foundation/city/fonts/` into `addons/foundation/city/pixel/letters.png`. `LICENSES.md` in that folder names the copyright holder and licence of each: the SIL Open Font License 1.1 (`OFL.txt`) or the Apache License 2.0 (`APACHE.txt`).

## gd-retroterrain

Foundation Phase 0 was visually and conceptually informed by [NickToony/gd-retroterrain](https://github.com/NickToony/gd-retroterrain), Copyright (c) 2025 Nick Hope, distributed under the MIT License.

The reference demonstrates a regular height grid, quantized retro terrain, `SurfaceTool` mesh generation, optional smooth normals, vertex-driven surface appearance, and per-cell diagonal selection. Foundation reimplements the relevant geometric ideas behind an original data-first, chunked API; no source files, textures, shaders, or assets from gd-retroterrain are copied into this repository.

The reference project's MIT license is available at <https://github.com/NickToony/gd-retroterrain/blob/master/LICENSE>.

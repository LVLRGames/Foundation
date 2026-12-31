# Third-party notices

## Furniture, window and street kit

The models in `addons/foundation/city/kit/` come from the project's ArtBench workspace. Each `<period>.res` and `<period>.json` packs the world kit and exterior kit exported with its Workshop generator; the five `.gltf` files are single models from the same workspace. `wall_far.png` was drawn by a script for this project, and `floor.png` is a recoloured crop of the workspace's wall atlas.

## gd-retroterrain

Foundation Phase 0 was visually and conceptually informed by [NickToony/gd-retroterrain](https://github.com/NickToony/gd-retroterrain), Copyright (c) 2025 Nick Hope, distributed under the MIT License.

The reference demonstrates a regular height grid, quantized retro terrain, `SurfaceTool` mesh generation, optional smooth normals, vertex-driven surface appearance, and per-cell diagonal selection. Foundation reimplements the relevant geometric ideas behind an original data-first, chunked API; no source files, textures, shaders, or assets from gd-retroterrain are copied into this repository.

The reference project's MIT license is available at <https://github.com/NickToony/gd-retroterrain/blob/master/LICENSE>.

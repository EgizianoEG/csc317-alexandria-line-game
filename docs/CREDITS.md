# Asset Credits & Licensing — Alexandria Line

All third-party photo-scanned PBR materials below are released under the **CC0 1.0 Universal (Public Domain)** license and calibrated against empirical swatches in `assets/map_data/blueprints/visual_reference_brief.json` via `tools/map_compiler/build_textures.py`.

## CC0 Photo-Scanned PBR Textures

| Role | Asset Name | Author | Source URL | License | Maps Used |
| :--- | :--- | :--- | :--- | :--- | :--- |
| asphalt | Asphalt 033 | Lennart Demes (ambientCG) | <https://ambientcg.com/a/Asphalt033> | CC0 1.0 Universal (Public Domain) | ao, color, displacement, normal, roughness |
| plaster | Plaster 001 | Lennart Demes (ambientCG) | <https://ambientcg.com/a/Plaster001> | CC0 1.0 Universal (Public Domain) | color, displacement, normal, roughness |
| gravel | Gravel 022 | Lennart Demes (ambientCG) | <https://ambientcg.com/a/Gravel022> | CC0 1.0 Universal (Public Domain) | ao, color, displacement, normal, roughness |
| concrete | Concrete 034 | Lennart Demes (ambientCG) | <https://ambientcg.com/a/Concrete034> | CC0 1.0 Universal (Public Domain) | color, displacement, normal, roughness |
| paving | Paving Stones 131 | Lennart Demes (ambientCG) | <https://ambientcg.com/a/PavingStones131> | CC0 1.0 Universal (Public Domain) | ao, color, displacement, normal, roughness |
| masonry | Bricks 059 | Lennart Demes (ambientCG) | <https://ambientcg.com/a/Bricks059> | CC0 1.0 Universal (Public Domain) | ao, color, displacement, normal, roughness |

## Project-Generated Trim-Sheets & Station Signage (`CC0` / Project Original)

- `assets/textures/world/alexandria_facade_albedo.png`, `_normal.png`, `_orm.png`, `_emissive_mask.png` — `2048x2048` Belle Époque & mid-rise facade trim-sheet assembled by `tools/map_compiler/build_textures.py` from CC0 plaster/concrete PBR maps + procedural architectural moldings, louvered shutters, wrought ironwork, and window emission masks.
- `assets/textures/world/road_rail_albedo.png`, `_normal.png`, `_orm.png` — `2048x2048` road/rail/platform trim-sheet assembled from CC0 asphalt, granite paving, gravel ballast, concrete PBR maps + procedural tactile warning strip and hazard curb blocks.
- `assets/textures/world/corniche_stone_albedo.png`, `_normal.png`, `_orm.png` — `2048x2048` Corniche seawall, promenade paving, and marine tetrapod concrete trim-sheet assembled from CC0 masonry, paving, and concrete PBR maps.
- `assets/textures/world/sign_raml_station.png`, `sign_qaed_ibrahim.png`, `sign_azarita.png` — `1024x256` bilingual Arabic/English enamel station sign textures in Raml cobalt blue (`#1F3A6D`) & cream (`#EDE3D2`).

## Poly Haven CC0 HDRIs & 2K PBR Materials (Git LFS)

Fetched via `tools/assets/fetch_cc0_assets.py` under the **CC0 1.0 Universal (Public Domain)** license ([Poly Haven License](https://polyhaven.com/license)).

### HDRI Skyboxes (2K `.exr`)

| Output File | Asset Name (Slug) | Authors | Source URL | License |
| :--- | :--- | :--- | :--- | :--- |
| `assets/hdris/alexandria_day.exr` | Kloofendal 48d Partly Cloudy (Pure Sky) (`kloofendal_48d_partly_cloudy_puresky`) | Greg Zaal, Jarod Guest | <https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky> | [CC0](https://polyhaven.com/license) |
| `assets/hdris/alexandria_golden_hour.exr` | Qwantani Sunset (Pure Sky) (`qwantani_sunset_puresky`) | Greg Zaal, Jarod Guest | <https://polyhaven.com/a/qwantani_sunset_puresky> | [CC0](https://polyhaven.com/license) |

### 2K PBR Texture Sets (`albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg`)

| Set Folder | Asset Name (Slug) | Authors | Source URL | License | Maps |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `assets/textures/pbr/asphalt/` | Asphalt 04 (`asphalt_04`) | Sergej Majboroda, Jenelle van Heerden | <https://polyhaven.com/a/asphalt_04> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |
| `assets/textures/pbr/ballast/` | Gravel Floor (`gravel_floor`) | Matterfield, Jenelle van Heerden | <https://polyhaven.com/a/gravel_floor> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |
| `assets/textures/pbr/cobble/` | Cobblestone Floor 08 (`cobblestone_floor_08`) | Rob Tuytel | <https://polyhaven.com/a/cobblestone_floor_08> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |
| `assets/textures/pbr/paving/` | Concrete Pavers (`concrete_pavers`) | Amal Kumar | <https://polyhaven.com/a/concrete_pavers> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |
| `assets/textures/pbr/limestone/` | Sandstone Blocks 05 (`sandstone_blocks_05`) | Rob Tuytel | <https://polyhaven.com/a/sandstone_blocks_05> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |
| `assets/textures/pbr/plaster/` | Plastered Wall (`plastered_wall`) | Amal Kumar | <https://polyhaven.com/a/plastered_wall> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |

| `assets/textures/pbr/grass/` | Leafy Grass (`leafy_grass`) | Charlotte Baglioni | <https://polyhaven.com/a/leafy_grass> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |
| `assets/textures/pbr/brick/` | Red Brick 03 (`red_brick_03`) | Rob Tuytel | <https://polyhaven.com/a/red_brick_03> | [CC0](https://polyhaven.com/license) | `albedo.jpg`, `normal_gl.jpg`, `rough.jpg`, `ao.jpg` |

### CC0 3D Models (Poly Haven glTF, fetched via `tools/assets/fetch_cc0_extra.py`)

| Folder / Derivative Output | Asset Name (Slug) | Authors | Source URL | License |
| :--- | :--- | :--- | :--- | :--- |
| `assets/models/cc0/grass_medium_01/` (used in `assets/models/world/props_glb/park_shrub.glb`) | Grass Medium 01 (`grass_medium_01`) | Rob Tuytel, Rico Cilliers | <https://polyhaven.com/a/grass_medium_01> | [CC0](https://polyhaven.com/license) |
| `assets/models/cc0/fern_02/` (used in `assets/models/world/props_glb/park_shrub.glb`) | Fern 02 (`fern_02`) | Rob Tuytel, Rico Cilliers | <https://polyhaven.com/a/fern_02> | [CC0](https://polyhaven.com/license) |
| `assets/models/cc0/CoffeeCart_01/` | Coffee Cart 01 (`CoffeeCart_01`) | Joe Seabuhr | <https://polyhaven.com/a/CoffeeCart_01> | [CC0](https://polyhaven.com/license) |
| `assets/models/cc0/fire_hydrant/` | Fire Hydrant (`fire_hydrant`) | Gonçalo Felício | <https://polyhaven.com/a/fire_hydrant> | [CC0](https://polyhaven.com/license) |

### Project-Original Blender Subdivision-Surface Vehicle Props (`CC0` / Project Original)

- `assets/models/world/props_glb/parked_car_taxi.glb` — Alexandria Black-and-Yellow Taxi Subdivision-Surface sedan (glossy jet-black lower body/pillars, Alexandria taxi-yellow `#E5A91A` hood/roof/trunk/bumpers, illuminated TAXI roof sign, 5-spoke alloy rims with brake calipers, reflective glass, Egyptian taxi plates).
- `assets/models/world/props_glb/parked_car_sedan.glb` — Glossy metallic silver-grey (`#9DA4AC`) Subdivision-Surface sedan (5-spoke alloy rims with brake calipers, reflective glass, Egyptian private plates).

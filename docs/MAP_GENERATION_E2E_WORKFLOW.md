# Alexandria Line — End-to-End Map Generation Workflow (Godot 4.8)

This document records the complete end-to-end (E2E) world-generation pipeline executed for **Alexandria Line** (`seg_00_raml_terminus`, `seg_01_raml_to_qaed_ibrahim`, and `seg_02_qaed_ibrahim_to_azarita`) under **Godot 4.8 (`gl_compatibility` / OpenGL 3.3)**, from reference photo inspection and live OpenStreetMap extraction through automated 5-gate QA verification.

---

## 1. Architecture & Engineering Rules

### 1.1 Coordinate System & Elevations

- **Origin `(0, 0, 0)`:** Mahatet El Raml (`node 5149459855`: `lat0 = 31.2014345`, `lon0 = 29.9010964`).
- **Projection:** Local Tangent ENU mapped to Godot Right-Handed Y-Up (`1.0 unit = 1.0 m`):
  - `+X` = East, `-Z` = North (Bahri / Seaward), `+Z` = South (Qibly / Inland), `+Y` = Up.
- **Vertical Datum:**
  - Mediterranean Sea MSL: `Y = 0.0 m`
  - Corniche Seawall Crest: `Y = 3.80 m` (with `0.60 m` low safety parapet to `4.40 m`)
  - Top-of-Rail (TOR): `Y = 4.20 m`
  - Contact Wire Height: `5.70 m` above TOR (`[5.50, 6.00 m]`), messenger `+0.85 m` (`6.55 m` above TOR)

### 1.2 5-Layer Separation of Concerns

1. **Data Layer (`assets/map_data/blueprints/*.json`, `scripts/data/*.gd`, `assets/map_data/specs/*.tres`):** Immutable engineering standards, route manifests, hero landmark definitions, `TramSpec`, `StationData`, `SegmentMetadata`.
2. **Offline Compiler / Generator Layer (`tools/map_compiler/*.py`, `scripts/world/gen/*.gd`):** Runs only at build/compile time to fetch OSM, compile `.geo.json` / `.placements.json` / `.adjustments.json`, build textures/props/landmarks, and bake chunked `.res` + `.tscn` segments.
3. **Domain / Simulation Layer (`scripts/world/*.gd`):** `TimeOfDayBus` (autoload), `EnvironmentRig`, `TrackGraphManager`, `TrackSwitch`, `ManualSwitchLever`, `TrafficOfficerController`, `StationZone`, `TramSpawnPoint`, `CorridorStreamer`, and `BakedMultiMeshInstance`.
4. **Presentation / View Layer (`scenes/world/`, `shaders/`, `assets/textures/world/`, `assets/models/world/`):** Chunked `ArrayMesh`es (`<= 4` materials/chunk), `gl_compatibility` shaders, hero landmark scenes, and `MultiMesh` props.
5. **QA / Verification Layer (`scripts/world/qa/*.gd`):** Headless clearance/seam/contract/static-budget gates and live OpenGL 3.3 multi-camera rendering verification.

### 1.3 Physics Layers (`project.godot` `[layer_names/3d_physics]`)

- **Layer 1 (`WorldStatic`, bit `1`):** Ground, roads, seawall/parapet, platforms, buildings, landmarks.
- **Layer 2 (`TramBody`, bit `2`):** Rolling stock chassis/bogies.
- **Layer 3 (`TramSensors`, bit `4`):** `StationZone` stop volumes (`monitoring = true`, `monitorable = false`).
- **Layer 4 (`TrafficAndNPC`, bit `8`):** Walkable/drivable surfaces (ground, roads, platforms).
- **Layer 5 (`CameraBlocker`, bit `16`):** Buildings, landmarks, platforms, and seawall/parapet. **Excluded** from catenary wires, masts, lamp cones, and palms so `ChaseSpringArm` (`collision_mask = 16`) glides without jitter.

### 1.4 Authentic Alexandria Operations

- **Zero automated tram traffic lights or rail red/green signals** anywhere in the corridor.
- **Manual Track-Switch Levers (`ManualSwitchLever`, group `"switch_levers"`):** Placed at all 7 topological switch nodes (`5810380947`, `5149459857`, `5810380937`, `1884999056`, `6446573608`, `6446573609`, `6446573597`).
- **Traffic Officers (`TrafficOfficerController`, group `"traffic_officers"`):** Placed at major car-tram crossings (`xing_safeya_zaghloul`, `xing_qaed_ibrahim_plaza`, `xing_champollion`) to direct road vehicles only; tram movement remains under driver discretion.

---

## 2. Environment & Tooling Prerequisites

- **Python 3.13 (Windows):** `py -3.13` (`PIL`, `numpy`, `requests`). Avoid bare `python` if MSYS2 `mingw64` Python is on `PATH`.
- **Godot 4.8 Console:** `H:\Tools\Godot_v4.8-stable_win64_console.exe`
  - Headless (`--headless`): Used for asset generation, scene packing, and Gates 1–4 static/geometric QA.
  - Windowed OpenGL 3.3 (`--rendering-method gl_compatibility --windowed --resolution 1280x720`): Used for Gate 4 live GPU draw/triangle telemetry and Gate 5 screenshot capture (headless uses `RendererDummy` and cannot rasterize frames).

---

## 3. End-to-End Pipeline Stages

### Stage 1 — Parallel Batch 1: Visual Reference Audit & Live OSM Fetch

#### Phase 0: Visual Reference Audit

- **Input:** 10 historical and modern reference photographs in `docs/references/`.
- **Output:** [`assets/map_data/blueprints/visual_reference_brief.json`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/assets/map_data/blueprints/visual_reference_brief.json)
- **Extracted Ground Truth:**
  - 24 calibrated sRGB/linear color swatches (Belle Époque cream/ochre/sandstone/terracotta stuccos, Mediterranean green/brown shutters, Raml cobalt-blue & cream, Madina yellow, Corniche limestone, harbor water, nocturnal sodium amber & warm tungsten glow).
  - Observed floor counts and architectural proportions for Mahatet El Raml, Cecil Hotel (6 floors), El Qaed Ibrahim Mosque (~24 m prayer hall + octagonal *shakhsheekha* + ~60 m clock minaret + ~28–34 perimeter palms), and the Azarita corridor.

#### Phase 1A: Live OSM Overpass Fetch & Topology Verification

- **Script:** [`tools/map_compiler/fetch_osm.py`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/tools/map_compiler/fetch_osm.py)
- **Command:**

  ```powershell
  py -3.13 tools/map_compiler/fetch_osm.py
  ```

- **Outputs:**
  - [`assets/map_data/raw/alexandria_corridor.overpass.json`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/assets/map_data/raw/alexandria_corridor.overpass.json) (`13,414` elements via `maps.mail.ru` Overpass mirror)
  - [`assets/map_data/raw/topology_summary.json`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/assets/map_data/raw/topology_summary.json)
- **Key Rules Enforced:** Queries `way["railway"~"tram|disused"]` + `route=tram` relations + explicit verified way IDs (`530266075`, `28817577`, `178125340`, `614224642`, `687668606`, `44639695`, `509244232`, `1181222683`, etc.), coastline `way 9557087` (`820` nodes), and detects all 7 degree `>= 3` switch nodes plus El Qaed Ibrahim balloon loop `687668606` (`119.651 m`, min radius `15.504 m`).

---

### Stage 2 — Sync Gate 1: Blueprint & Placement Compilation (Phase 1B)

- **Blueprints Authored:**
  - [`assets/map_data/blueprints/tram_standards.json`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/assets/map_data/blueprints/tram_standards.json)
  - [`assets/map_data/blueprints/route_manifest.json`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/assets/map_data/blueprints/route_manifest.json)
  - [`assets/map_data/blueprints/landmarks.json`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/assets/map_data/blueprints/landmarks.json)
- **Scripts:**
  - [`tools/map_compiler/compile_map.py`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/tools/map_compiler/compile_map.py)
  - [`tools/map_compiler/verify_compiled.py`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/tools/map_compiler/verify_compiled.py)
- **Commands:**

  ```powershell
  py -3.13 tools/map_compiler/compile_map.py
  py -3.13 tools/map_compiler/verify_compiled.py
  ```

- **Operations Performed:**
  - Clips tracks, roads, and coastline `9557087` at exact perpendicular corridor spine planes (`s = -320.0, +165.0, +410.0, +710.0 m`) so adjacent segment boundaries share identical coordinates and tangents (`0.0000 mm` seam delta).
  - Applies asymmetric clipping: unclipped Bahri (`-Z`) + `250 m` offshore sea apron; Qibly (`+Z`) `0..60 m` full detail + `60..110 m` backdrop + cull `> 110 m`.
  - Dual-key suppresses OSM buildings matching `landmarks.json` (`osm_way_id` + `suppress_polygon_xz`).
  - Synthesizes deterministic FNV-1a building heights and fills unmapped Qibly streetwall gaps in `seg_01` / west `seg_02` (strictly clear of OSM buildings, roads, and tracks).
  - Retracts any building vertex violating `2.30 m + curve_overthrow` clearance and logs adjustments to `assets/map_data/compiled/<seg_id>.adjustments.json`.
  - Emits `<seg_id>.geo.json` and `<seg_id>.placements.json` (platforms at `1.33 m` coping offset = `0.08 m` carbody gap, catenary masts/wires, 7 manual switch levers, 3 traffic officers, Corniche piers, tetrapods, double-arm lanterns, date palms, bollards, awnings, rooftop tanks/ACs, parked taxis/sedans, and `TramSpawnPoint` markers).
- **Exit Gate 1 Result:** Passed with `0` errors.

---

### Stage 3 — Parallel Batch 2: Textures/Shaders, Props/Landmarks & Domain Contracts

#### Phase 2A: CC0 PBR Sourcing, Trim-Sheets & Shaders

- **Script:** [`tools/map_compiler/build_textures.py`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/tools/map_compiler/build_textures.py)
- **Command:**

  ```powershell
  py -3.13 tools/map_compiler/build_textures.py
  ```

- **Outputs:**
  - Downloads 6 CC0 photo-scanned PBR packs from ambientCG (`Asphalt033`, `Plaster001`, `Gravel022`, `Concrete034`, `PavingStones131`, `Bricks059`) and records full attribution in [`docs/CREDITS.md`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/docs/CREDITS.md).
  - Assembles `2048x2048` Albedo/Normal/ORM trim-sheets (`alexandria_facade_*`, `road_rail_*`, `corniche_stone_*`), `alexandria_facade_emissive_mask.png`, and `1024x256` bilingual Arabic/English station signs (`sign_raml_station.png`, `sign_qaed_ibrahim.png`, `sign_azarita.png`) in `assets/textures/world/`.
  - Authors 4 `gl_compatibility` shaders in `shaders/`: `water_seafront.gdshader`, `alexandria_facade.gdshader`, `lamp_cone_add.gdshader`, `catenary_wire.gdshader`.

#### Phase 2B: Modular Prop Kit & Hero Landmark Builders

- **Scripts:**
  - [`scripts/world/gen/prop_mesh_factory.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/gen/prop_mesh_factory.gd)
  - [`scripts/world/gen/landmark_builder.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/gen/landmark_builder.gd)
- **Outputs (baked at Sync Gate 2):** 18 modular prop `.res` meshes in `assets/models/world/props/` and 6 hero landmark `.tscn` scenes in `scenes/world/landmarks/` with `WorldStatic + CameraBlocker` (`collision_layer = 17`) and `night_emissive_surfaces`.

#### Phase 3A: World Domain Contract & Project Configuration

- **Project Config:** [`project.godot`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/project.godot) (`TimeOfDayBus` autoload, 3D physics layers 1–5, `[shader_globals]` `tod_night_factor` & `tod_sun_dir`, `gl_compatibility`, `msaa_3d = 1`, `4096` shadow atlas).
- **Data Layer:** `scripts/data/tram_spec.gd`, `station_data.gd`, `segment_metadata.gd` + `assets/map_data/specs/*.tres` (`kinki_sharyo_raml_3car.tres`, `tatra_yug_k1e6.tres`, `duewag_madina_yellow.tres`).
- **Domain Controllers (`scripts/world/`):** `time_of_day_bus.gd`, `environment_rig.gd`, `track_graph_manager.gd`, `track_switch.gd`, `manual_switch_lever.gd`, `traffic_officer_controller.gd`, `station_zone.gd`, `tram_spawn_point.gd`, `corridor_streamer.gd`, `baked_multimesh_instance.gd`.

---

### Stage 4 — Sync Gate 2 & Segment Synthesis (Phase 3B)

- **Scripts:**
  - [`scripts/world/gen/mesh_builders.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/gen/mesh_builders.gd)
  - [`scripts/world/gen/build_segment.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/gen/build_segment.gd)
- **Commands:**

  ```powershell
  & "H:\Tools\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://scripts/world/gen/landmark_builder.gd
  & "H:\Tools\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://scripts/world/gen/build_segment.gd -- --all --build-world
  ```

- **Passes Executed (A → F):**
  - **Pass A:** `100 m` chunked terrain, Corniche seawall, `0.60 m` parapet, and opaque Mediterranean sea apron (`+250 m` offshore with `COLOR.r` shore gradient).
  - **Pass B:** Chunked roads, granite-sett / ballasted track beds, brushed steel rails (`1.435 m` gauge), and decoupled `Path3D` (`Curve3D`) edges (`bake_interval = 0.5`, `0.25` on loop `687668606`).
  - **Pass C:** Chunked 3D buildings with per-story tiled UVs, protruding balconies/cornices, and `ConvexPolygonShape3D` colliders (`collision_layer = 17`).
  - **Pass D:** Platforms (`0.32 m` height, tactile yellow strip, bilingual sign boards), crossed-quad catenary wire chunks (`2.4 cm` ribbon, `visibility_range_end = 260.0`), and instantiated hero landmarks.
  - **Pass E:** `BakedMultiMeshInstance` prop containers with explicit `custom_aabb` and `VISIBILITY_RANGE_FADE_DISABLED`.
  - **Pass F:** Wired `StationZone`, `TrackSwitch` + `ManualSwitchLever`, `TrafficOfficerController`, and `TramSpawnPoint` nodes; packed `scenes/world/segments/*.tscn` and `scenes/world/alexandria_world.tscn`; mounted into [`scenes/main.tscn`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scenes/main.tscn) with Cab/Chase/Orbit preview controls in [`scripts/main.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/main.gd).

---

### Stage 5 — Sync Gate 3: Automated 5-Gate QA & Self-Healing Loop (Phase 4)

- **Scripts:**
  - [`scripts/world/qa/run_qa_gates.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/qa/run_qa_gates.gd) (Gates 1–4 static/geometric/contract checks)
  - [`scripts/world/qa/render_qa_views.gd`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/qa/render_qa_views.gd) (Gate 4 live OpenGL 3.3 metrics + Gate 5 Day `15:30` & Evening `19:45` multi-camera renders)
- **Commands:**

  ```powershell
  & "H:\Tools\Godot_v4.8-stable_win64_console.exe" --headless --path . --script res://scripts/world/qa/run_qa_gates.gd
  & "H:\Tools\Godot_v4.8-stable_win64_console.exe" --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --script res://scripts/world/qa/render_qa_views.gd
  ```

#### Key Issues Caught & Resolved During Self-Healing QA

1. **Headless `MultiMesh` Transform Serialization:** Godot 4 `--headless` (`RendererDummy`) dropped GPU `MultiMesh` transform buffers when packing `.tscn` segments. **Fix:** Added [`BakedMultiMeshInstance`](file:///g:/Coding/ACADEMIC/csc317-alexandria-line-game/scripts/world/baked_multimesh_instance.gd) (`baked_transforms: Array[Transform3D]`) so all palms, lanterns, lamp cones, tetrapods, and vehicles re-upload cleanly at runtime.
2. **OpenGL 3.3 Draw-Call Budget (`450 -> 192`):** Multi-surface props and 8–12 surface hero landmarks multiplied across 4 directional shadow splits pushed peak draws to `450` at Raml Station. **Fix:** Added `PropMeshFactory.merge_surface_into()` to consolidate opaque prop and landmark structural geometry into single vertex-colored PBR surfaces and disabled `cast_shadow` on small/low props (`bollards`, `awnings`, `tetrapods`, `parked_cars`, `switch_levers`, `traffic_officers`, `rooftop_clutter`), cutting peak OpenGL 3.3 draw calls to **`192`** (`< 260`).
3. **Daylight Exposure & Per-Floor Facade Tiling:** Tuned `EnvironmentRig` day sun energy (`0.78`), ambient (`0.28`), and ACES exposure (`0.84`), switched `CorridorGround` to weathered paving (`#746D64`), and tiled upper building stories per `3.2 m` floor in `mesh_builders.gd`.
4. **Platform & Switch Lever Clearances in Raml Throat:** Verified platform edges against non-served adjacent tracks in `verify_compiled.py`, moving Raml outer platforms to `city_tram_west_bahri` and `raml_stub_bay_3` and shifting `qaed_ibrahim_bahri` clear of the loop merge (`0.08 m` carbody gap, `0` intrusions).

---

## 4. Expanding the Corridor (Future Stations)

To append `seg_03_azarita_to_el_shatby` (**Mustafa Zayan → El Shoban El Muslmen → El Shatby**):
1. Set `active: true` for `seg_03_azarita_to_el_shatby` (`s_min_m = 710.0`, `boundary_in.inherit_from_segment = "seg_02_qaed_ibrahim_to_azarita"`) in `route_manifest.json`.
2. Add Bibliotheca Alexandrina (`way 97409601`) and Planetarium (`way 157879323`) overrides to `landmarks.json` and their `.tscn` builders to `landmark_builder.gd`.
3. Re-run `compile_map.py`, `verify_compiled.py`, `landmark_builder.gd`, `build_segment.gd -- --segment seg_03_azarita_to_el_shatby --build-world`, and the Phase 4 QA scripts without modifying `seg_00..seg_02` or `scripts/tram/*`.

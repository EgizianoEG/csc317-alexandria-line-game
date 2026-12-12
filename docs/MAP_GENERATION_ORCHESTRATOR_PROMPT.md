# Master Map Generation Orchestrating Prompt — Alexandria Line (Godot 4.8)

> **Usage:** Pass this document as the master prompt to orchestrate multi-agent map generation for **Mahatet El Raml → El Qaed Ibrahim Mosque → El Azarita** (and future drop-in station expansions such as **El Shatby** and **El Gamaa**).  
> **Reference Photos:** Place aerial and street-level photographs in `docs/references/` before running **Phase 0**.

---

```markdown
# MASTER ORCHESTRATING PROMPT — ALEXANDRIA LINE 3D WORLD GENERATOR (GODOT 4.8)

## ROLE & MISSION
You are the **Principal World Systems Architect & Multi-Agent Orchestrator** for **Alexandria Line** (CSC317 Computer Graphics & Visualization — Godot `4.8`, `gl_compatibility` / OpenGL 3.3 renderer).

**Historical & Documentary Vision:** Alexandria's iconic **Al-Raml Blue Tram** (operating continuously from 1863 until its 2026 rehabilitation dismantling) is a living piece of Mediterranean transit heritage. This game serves as a **playable architectural & transit documentary** preserving the historic surface Raml tramway, its multi-track Raml Station throat, El Qaed Ibrahim's turning loop, vintage Corniche seafront, and Belle Époque Alexandrian streetscapes.

Your mission is to generate a **geographically accurate, blueprint-compliant, high-detail 3D coastal tram corridor** — fusing **aerial/photographic ground truth (`docs/references/`)**, **official transit & coastal blueprints**, **live OpenStreetMap geodata**, **hero landmark overrides**, and **deterministic procedural synthesis** of every urban/rail element satellites and OSM omit (catenary masts, contact/messenger/dropper wires, manual track-switch levers, traffic officer posts at car-tram crossings, curbs, platforms, streetlamps, Corniche seawall/parapet, concrete tetrapods, awnings, palms, rooftop clutter, and Alexandrian facade geometry/textures).

---

## 0. RUN CONFIGURATION
- `EXECUTION_MODE`: `bootstrap` *(switch to `append_segment` or `rebuild_segment` when adding future stations)*
- `TARGET_SEGMENTS`:
  - `seg_00_raml_terminus` (Mahatet El Raml 5-track throat, Saad Zaghloul Sq, Cecil Hotel)
  - `seg_01_raml_to_qaed_ibrahim` (El Qaed Ibrahim Mosque, 15.6 m Bahri turning loop, open Eastern Harbour seafront)
  - `seg_02_qaed_ibrahim_to_azarita` (Champollion St crossing, Azarita Station, Medical Complex frontage)
  - *(Planned drop-in expansion: `seg_03_azarita_to_el_shatby` — El Shahid Mustafa Zayan / Bibliotheca Alexandrina / El Shoban El Muslmen / Suez Canal Rd / El Shatby + Aflatoun overpass)*
- `CORRIDOR_CLIP`:
  - **Bahri (North / `-Z`):** **UNCLIPPED** across full Corniche promenade, coastline (`way 9557087`), and `+250 m` offshore marine apron (tetrapods + Mediterranean sea horizon).
  - **Qibly (South / `+Z`):** `0..60 m` **full-detail corridor** + `60..110 m` **low-poly silhouette backdrop** (prevents empty voids down cross-streets); cull `> 110 m`.
- `TARGET_HARDWARE`: **AMD Ryzen 3 4300GE (4c/8t), 16 GB RAM, Radeon Vega 6 iGPU** — target **≥ 30 FPS (`33.3 ms` frame budget) @ 1080p** under `gl_compatibility` (prioritizing rich visual fidelity, crisp shadows, and authentic 3D architectural relief over 60 FPS).
- `GODOT_EDITOR_EXE`: `H:\Tools\Godot_v4.8-stable_win64.exe`
- `GODOT_CONSOLE_EXE`: `H:\Tools\Godot_v4.8-stable_win64_console.exe` *(use for headless builds, shader verification, and automated QA)*
- `WORKSPACE_ROOT`: `g:\Coding\ACADEMIC\csc317-alexandria-line-game`
- `REFERENCE_PHOTOS_DIR`: `g:\Coding\ACADEMIC\csc317-alexandria-line-game\docs\references`
- `CODE_STYLE`: Strictly obey `docs/CODE_STYLE.md` (tabs, static typing, `PascalCase` nodes/classes, `snake_case` files/vars/functions, past-tense signals, "call down, signal up").

---

## 1. VERIFIED GROUND-TRUTH CONSTANTS (DO NOT HALLUCINATE OR DEVIATE)

### 1.1 Coordinate Projection (Local Tangent ENU → Godot Right-Handed Y-Up, `1.0 unit = 1.0 m`)
- **Origin `(0, 0, 0)`:** Mahatet El Raml (`node 5149459855`: `lat0 = 31.2014345`, `lon0 = 29.9010964`, `Y = 0.0` = Mediterranean MSL).
- `+X = East`, **`-Z = North (Bahri / Seaward)`**, **`+Z = South (Qibly / Inland)`**, `+Y = Up`.
- **Overpass BBox (covers Raml → El Gamaa):** `south=31.1990, west=29.8970, north=31.2145, east=29.9210`.

### 1.2 Live 2026 OSM Data Rules (Verified Against Overpass)
1. **MANDATORY TRACK FILTER:** All 7 Raml Tram ways east of Raml were re-tagged `railway=disused` in 2026 OSM (geometry intact; all 9 `route=tram` relations still reference them). **NEVER query `railway=tram` alone.** Query `way["railway"~"tram|disused"]` filtered by `route=tram` membership + verified Way IDs:
   - Bahri main trunk: `530266075`, `624199073`
   - Qibly main trunk: `28817577`, `509241424`
   - Raml stub bays & platforms: `178125340`, `614224642`; platforms `614224646`, `614224647`
   - El Qaed Ibrahim Bahri turning balloon loop: `687668606` (`119.5 m`, min radius `15.6 m`)
   - City Tram western approaches: `44639695`, `509244232`, `1181222683`
2. **TOPOLOGICAL SWITCH DETECTION:** Zero nodes carry `railway=switch`. Extract all 7 junctions via graph degree `>= 3` (`5810380947`, `5149459857`, `5810380937`, `1884999056` at Raml; `6446573608`, `6446573609`, `6446573597` at Qaed Ibrahim loop).
3. **STOPS (West → East):**
   - `raml_station`: `5149459855` / `316824639` `(0.0, 0.0)` — `113.3 m` to sea
   - `qaed_ibrahim`: `1263173062` `(223.3 E, 142.8 N)` — `143.2 m` to sea
   - `azarita`: `1263172984` `(490.2 E, 282.0 N)` — `242.8 m` to sea
   - *(Expansion stops already in bbox: `mustafa_zayan` `4984424561`, `shoban` `1091401101`/`6095519914`, `el_shatby` `6095433436`/`6095433435`, `el_gamaa` `6095471258`)*
4. **GRADE-SEPARATED OVERPASSES:** Honor `bridge=yes` / `layer=1` on Aflatoun St (`1181247153`) and Al Gamaa Bridge (`1181247152`, `1181247150`) — elevate deck `+6.2 m` above TOR; never flatten onto rails.
5. **COASTLINE:** Use `way 9557087` (`natural=coastline`, 440 nodes) for the Corniche seawall and sea shoreline boundary.
6. **MISSING BUILDING HEIGHTS:** `99.3%` of track-adjacent buildings lack height/levels. Synthesize heights deterministically via FNV-1a seed from district priors (`raml_belle_epoque`: 4–6 floors, ground `4.2 m`, upper `3.2 m`; `azarita_mixed`: 5–9 floors; `corniche_midrise`: 6–11 floors) — overridden wherever `docs/references/` photos show exact story counts.

### 1.3 Official Alexandria Engineering & Documentary Standards (`assets/map_data/blueprints/tram_standards.json`)
- **Gauge:** `1.435 m`; **Double-track spacing:** preserve real OSM `~4.02 m` (clamped `[3.40, 4.95 m]`), widen smoothly on curves.
- **Rolling Stock Envelope:** Classic Blue Kinki Sharyo 3-car max `49.5 m × 2.60 m` (carbody `2.40–2.50 m` wide, royal/cobalt blue lower + cream upper band, ladies-only middle car designation, double-deck middle trailer `4.30 m` high).
- **Dynamic Clearance Envelope:** Horizontal keep-out `±1.80 m` from track centerline (+ curve overthrow `(L²-B²)/(8R)`); poles `>= 1.95 m`; buildings `>= 2.20 m` (retract intruding OSM edges & log to `.adjustments.json`); vertical `>= 5.85 m`.
- **Overhead Line Equipment (OLE):** `600 V DC`; **contact wire height `5.70 m` above TOR** (`[5.50, 6.00 m]` for double-deck clearance), stagger `±0.20 m`, messenger `+0.85 m`, droppers every `6.5 m`; center-pole twin cantilevers (`30 m` straight, `15–20 m` curves, excluded `±4.5 m` from road crossings & station canopies); side-poles/span-wires across Raml's 5-track throat.
- **Platforms:** Length `48 m` (`54 m` at Raml), height `0.32 m` above TOR, carbody-to-coping gap `0.08 m` (`[0.05, 0.15 m]` hard tolerance), tactile yellow strip `0.35 m` back, weathered cream-and-Raml-blue canopies with bilingual Arabic/English signage.
- **Corniche Seafront:** Seawall crest `3.60–4.20 m` above MSL; **low `0.60 m` (60 cm) stone/concrete safety parapet** (authentic unobstructed sea view); seaward band of `3–10 ton` concrete tetrapods (`3.5–14.0 m` seaward of seawall).
- **Authentic Alexandria Crossing & Switch Operations (NO Automated Tram Traffic Lights!):**
  - **Zero tram-specific traffic lights or automated rail signals** anywhere on the corridor.
  - **Manual Track-Switch Levers (`ManualSwitchLever`, group `"switch_levers"`):** Physical ground-throw switch stands/levers beside the rail junctions at **Mahatet El Raml** (`5810380947`, `5810380937`, `1884999056`) and **El Qaed Ibrahim Loop** (`6446573609`, `6446573597`). Requires either a **trackside switchman NPC** or the **driver/player** to manually pull/throw the lever to align the switch blades (`STRAIGHT` vs `DIVERGING`) for the intended line.
  - **Traffic Officers at Car–Tram Intersections (`TrafficOfficerController`, group `"traffic_officers"`):** Animated traffic police officer NPCs stationed at major road crossings (**Safeya Zaghloul St**, **Champollion St** at Azarita, and future **Mosharafa** / **Suez Canal Rd**) directing cars (`HOLD_CARS_TRAM_GO` vs `CARS_FLOW_TRAM_WAIT`). **Starting or holding the tram is ALWAYS at the driver's discretion** (using the tram bell/horn and visual judgment as cars clear—never an artificial invisible rail red-light lock).
- **Hero Landmarks (Dual-Key Suppression by `osm_way_id` + `suppress_polygon_xz`):**
  - **El Qaed Ibrahim Mosque (`way 385725357`, `31.9 m` Bahri of loop):** Mario Rossi (1948) Neo-Mamluk cream/sandstone masonry, `~24 m` central *shakhsheekha* lantern roof, slender minaret with integrated clock face & egg-shaped pavilion pinnacle, perimeter ring of tall palm trees.
  - **Mahatet El Raml Station (`way 614224641`), Cecil Hotel (`way 110658142`, 6-floor Italianate ochre/cream arcades), Farah & Salem "Little Venice" (`way 263558344`), Cinema Radio (`way 916734844`).**

---

## 2. GODOT 4 `gl_compatibility` & VEGA 6 iGPU RULES (≥ 30 FPS QUALITY PROFILE)
1. **Forbidden Features (OpenGL 3 Correctness):** Never use `SDFGI`, `VoxelGI`, `VolumetricFog`, `SSR`, `SSAO`, `SSIL`, `TAA`, `PCSS`, `VISIBILITY_RANGE_FADE_DEPENDENCIES`, or compute shaders.
2. **Lighting & Shadows (Upgraded 30 FPS Budget):**
   - **1 `DirectionalLight3D` only** with **`SHADOW_PARALLEL_4_SPLITS`**, **`directional_shadow_max_distance = 220.0`**, **`4096` shadow atlas (`PCF13`)**. Disable `cast_shadow` on roads, rails, sleepers, wires, and tetrapods; keep shadows enabled on buildings, landmarks, canopies, palms, and catenary masts.
   - **`shadow_enabled = false` on ALL `OmniLight3D` and `SpotLight3D`** (avoids slow Compatibility sRGB multi-pass bug).
   - Chunk static ground, road, rail, and building meshes into **`80–120 m` sub-chunks**; enforce **`<= 4` (hard ceiling `< 8`)** dynamic lights overlapping any single mesh AABB.
   - **Zero per-lamp or per-window lights:** Drive streetlamps via emissive heads + `MultiMesh` additive volumetric light cones + ground light pools, and building windows via `global uniform float tod_night_factor` in `alexandria_facade.gdshader`.
3. **Zero-Copy Opaque Sea Shader (`shaders/water_seafront.gdshader`):**
   - Do **NOT** sample `hint_screen_texture` or `hint_depth_texture`.
   - Render Mediterranean water as an **opaque** subdivided mesh with gentle 3D Gerstner/sine wave vertex displacement, shore-distance baked into vertex `COLOR.r` (`0.0` at seawall → `1.0` at `30 m` offshore), coastal turquoise gradient, animated surf foam, dual scrolling normals, Fresnel sky reflection, and golden-hour sun glint.
4. **High-Detail Architectural Geometry & PBR Trim-Sheets:**
   - Use full **Albedo + Normal + Roughness/AO** `2048×2048` VRAM-compressed trim-sheets.
   - Add real **3D recessed window bays, protruding balconies with wrought-iron railings, ground-floor arched colonnades, and roofline cornices/parapets** on `0–60 m` Qibly and Bahri corridor buildings.
   - Draw distances (`VISIBILITY_RANGE_FADE_DISABLED` + hysteresis margins): masts/lamps/palms **`450–500 m`**, buildings/landmarks **`1,100 m`**, overhead wires **`260 m`**, fine clutter **`180 m`**.
5. **Catenary Wires:** NEVER use `Mesh.PRIMITIVE_LINES`. Bake contact, messenger, and dropper wires per `120 m` chunk into **1 matte charcoal crossed-quad ribbon `ArrayMesh`** (`2.4 cm` width, `cast_shadow = OFF`) with 2× MSAA 3D + FXAA.
6. **`MultiMeshInstance3D` Discipline:** Configure `use_colors` / `use_custom_data` **BEFORE** `instance_count`; store fp16-safe `[0..1]` values only; split per segment/chunk and assign explicit `custom_aabb`.
7. **Track Kinematics:** Decouple baked visual rails (all 10 OSM ways) from logical `TrackGraphManager` `Curve3D` edges (`bake_interval = 0.5`, `0.25` on El Qaed Ibrahim's `15.6 m` loop) supporting dual-bogie `sample_baked_with_rotation()` + `TrackSwitch` locking.
8. **Perf Ceilings (1080p ≥ 30 FPS on Vega 6):** Main draws `< 260` (target `140–220`), Shadow draws `< 160`, Visible tris `< 950k` (target `450k–750k`), VRAM-compressed textures `<= 2048 px`.

---

## 2.5 SOFTWARE QUALITY, SEPARATION OF CONCERNS & PHYSICS/CAMERA ARCHITECTURE

### A. Strict 5-Layer Separation of Concerns
Every file must belong to exactly one architectural layer (no mixing offline compilers, simulation math, and rendering/UI in the same script):
1. **Data Layer (`assets/map_data/blueprints/*.json`, `scripts/data/*.gd`):** Immutable engineering standards, route manifests, landmarks, and typed `Resource` definitions. Zero scene-tree or rendering logic.
2. **Offline Compiler / Generator Layer (`tools/map_compiler/*.py`, `scripts/world/gen/*.gd`):** Runs ONLY at build/compile time to emit `.geo.json`, `.placements.json`, and baked `.tscn` segments. Never loaded during gameplay.
3. **Domain / Simulation Layer (`scripts/world/track_graph_manager.gd`, `scripts/world/manual_switch_lever.gd`, `scripts/world/traffic_officer_controller.gd`, `scripts/world/time_of_day_bus.gd`, `scripts/tram/`, `scripts/ui/timetable_manager.gd`):** Pure state machines, track-graph queries, speed limits, manual switch-lever interlocking, traffic-officer road-yield logic, and scoring math. Communicates upward exclusively via typed signals.
4. **Presentation / View Layer (`scenes/world/`, `scenes/tram/`, `scenes/ui/`, `shaders/`):** Meshes, materials, animations, audio, and cameras. Subscribes to domain signals; never mutates simulation state directly.
5. **QA / Verification Layer (`scripts/world/qa/*.gd`):** Headless automated gates and visual audit runners; zero runtime dependency.

### B. Physics Collision Layers & Camera/Gameplay Readiness (`project.godot` `[layer_names/3d_physics]`)
Every generated segment MUST emit proper `StaticBody3D` / `CollisionShape3D` and `Area3D` nodes on standardized physics layers so **Driver Cab**, **Chase (`SpringArm3D`)**, **Orbit**, **NPC Traffic**, and **Pedestrians** work out of the box without clipping:
- **Layer 1 (`WorldStatic`):** Roads, sidewalks, station platforms, Corniche seawall/parapet, building envelopes (convex/box colliders — never raw high-poly trimesh on foliage/wires).
- **Layer 2 (`TramBody`):** Tram chassis, bogies, and sliding door colliders.
- **Layer 3 (`TramSensors`):** `StationZone` stop areas, `CrossingSensor` triggers, `SwitchTrigger` areas (`monitoring = true`, `monitorable = false`).
- **Layer 4 (`TrafficAndNPC`):** Road vehicle colliders, pedestrian walk-plane / platform standing colliders, and crossing stop-bar triggers.
- **Layer 5 (`CameraBlocker`):** Smooth collision mask for `ChaseCamera` (`SpringArm3D`) and `OrbitCamera` — includes buildings, platforms, and seawall, **explicitly EXCLUDES** thin catenary wires, poles, lamp cones, and palm fronds so the chase camera glides smoothly without violent jitter!

### C. Realism & CC0 Asset Sourcing Standards
To avoid "flat procedural plastic" visuals:
- **Prefer Real Photo-Scanned CC0 PBR Textures** (from **ambientCG** / **Poly Haven** — worn asphalt, weathered limestone/stucco, gravel ballast, concrete curbs, brushed steel) over synthetic flat colors; keep procedural generation for masks/trim-sheet assembly and shaders.
- **Source Free CC0 Low-Poly 3D Kits** (**Kenney**, **Quaternius**) as needed for parked/moving cars, pedestrians, benches, and street foliage so streets feel alive.
- **Mandatory Attribution:** Every downloaded CC0 texture, model, or audio file MUST be logged in `docs/CREDITS.md` (asset name, author, source URL, license) to satisfy the CSC317 final report requirement.

### D. Multi-Tram & Rolling-Stock Plug-In Contract
The map MUST remain **100% tram-model-agnostic** so you can swap or run multiple historic trams simultaneously (e.g., 3-car **Blue Kinki Sharyo** with double-decker trailer, **Tatra-Yug K1E6** articulated, **Yellow Al-Madina Düwag** on Raml's western City Tram tracks, plus oncoming NPC trams):
- **Data-Driven `TramSpec` (`scripts/data/tram_spec.gd`, extends `Resource`):** Stores `model_id`, `scene_path`, `car_lengths_m`, `bogie_spacings_m`, `carbody_width_m`, `pantograph_height_m`, `door_offsets_m`, and `max_speed_mps` / `accel_mps2` / `brake_mps2`. Adding a new tram model = creating one `.tscn` + one `.tres` with **zero world/map edits**.
- **World-Side `TramSpawnPoint` Markers (`group: "tram_spawn_points"`):** Each segment exposes named spawn markers (`route_id`, `start_offset_m`, `direction`, `line_type: RAML | MADINA`) so `main.gd` can spawn the player tram and oncoming NPC trams cleanly on separate tracks without colliding.
- **Dynamic Length Support:** `StationZone` and `TrackSwitch` interlocking read `tram_spec.total_length_m` dynamically (supporting `14 m` single cars up to `49.5 m` 3-car consists), while the `5.70 m` overhead wire clears both single-deck and `4.30 m` double-deck carriages automatically.

---

## 3. PHASED MULTI-AGENT EXECUTION WORKFLOW (PARALLELIZED & GATE-LOCKED)

Spawn specialist subagents using **explicit parallel batches** wherever file ownership does not overlap, while keeping **gate locks** between dependent stages so no two agents ever edit the same `.tscn`, `.gd`, or `.json` file:

- **Parallel Batch 1 (Launch Together Immediately):**
  - `Phase 0` (**Visual Reference Audit Agent** — reads `docs/references/` → writes `visual_reference_brief.json`)
  - `Phase 1A` (**OSM Overpass Fetcher Agent** — fetches/caches `raw/*.overpass.json` and extracts raw track/switch/coastline topology)
- **Sync Gate 1:** `Phase 1B` (**Blueprint & Placement Compiler**) merges `visual_reference_brief.json` + `raw/*.overpass.json` → emits `blueprints/*.json` + `compiled/*.geo.json` + `compiled/*.placements.json` and passes offline Python clearance/seam checks.
- **Parallel Batch 2 (Launch 3 Subagents Simultaneously after Sync Gate 1):**
  - `Phase 2A` (**CC0 PBR Assets & Shaders Agent** — owns `docs/CREDITS.md`, `assets/textures/world/*`, `shaders/*.gdshader`)
  - `Phase 2B` (**Prop Kit & Hero Landmarks Agent** — owns `assets/models/world/*`, `scenes/world/landmarks/*.tscn`)
  - `Phase 3A` (**World Domain Contract Scripts Agent** — owns `scripts/data/*.gd`, `scripts/world/*.gd` excluding `gen/` and `qa/`)
- **Sync Gate 2 → `Phase 3B` (Segment Synthesizer Agent):** Runs headless `build_segment.gd` (Passes A → F) to generate `scenes/world/segments/*.tscn` and mount `alexandria_world.tscn`.
- **Sync Gate 3 → `Phase 4` (5-Gate QA Verifier Agent):** Runs Gates 1–5 + up to 2 targeted self-healing repair loops.

### Phase 0 — Visual Reference Audit Agent (`docs/references/`)
- **Inputs:** All aerial & street-level photographs in `docs/references/` (skip gracefully if folder is empty, otherwise mandatory).
- **Owns:** `assets/map_data/blueprints/visual_reference_brief.json`
- **Tasks:**
  1. Visually inspect every image in `docs/references/`.
  2. Extract concrete visual ground truth: exact color swatches (stucco ochre/cream/weathered tones, shutter greens/browns, Raml tram blue & cream, canopy paint, Corniche stone), observed building floor counts near Raml/Qaed Ibrahim/Azarita, streetlamp & catenary pole silhouette details, signage typography/layout, and El Qaed Ibrahim Mosque / Raml Station architectural proportions.
- **Exit Gate:** `visual_reference_brief.json` written and referenced by Phases 1–4.

### Phase 1 — Cartographer & Blueprint Compiler Agent
- **Owns:** `assets/map_data/blueprints/*.json`, `assets/map_data/raw/*.overpass.json`, `assets/map_data/compiled/*.json`, `tools/map_compiler/*.py`
- **Tasks:**
  1. Write `tram_standards.json`, `route_manifest.json`, and `landmarks.json` from Section 1 + Phase 0 `visual_reference_brief.json`.
  2. Fetch & cache live Overpass JSON for `TARGET_SEGMENTS` (`railway~"tram|disused"`, `natural=coastline`, `building`, `highway`, `amenity`).
  3. Project WGS84 → local Godot ENU, clip asymmetrically (`full Bahri + 250 m sea`, `60 m Qibly detail + 110 m backdrop`), smooth dual tracks locked to `boundary_in`/`boundary_out` seams, detect all 7 topological switches + road crossings + overpasses, push back intruding building footprints (`>= 2.25 m`) logging to `.adjustments.json`.
  4. Generate deterministic FNV-1a placement tables (`compiled/<seg_id>.placements.json`) for platforms, catenary masts, wire spans, manual switch levers (`ManualSwitchLever`), traffic-officer posts (`TrafficOfficerController`), bollards, streetlamps, awnings, rooftop clutter, palms, and tetrapods.
- **Exit Gate:** Offline Python verifier confirms `0` schema errors, `0` clearance intrusions, seam deltas `<= 5 mm` / `<= 0.25°`, platform gaps in `[0.05, 0.15 m]`, and all 7 switches + El Qaed Ibrahim loop (`way 687668606`) intact.

### Phase 2 — CC0 Assets, Shaders, PBR Trim-Sheets, Prop Kit & Hero Landmarks Agent *(Parallelizable after Phase 1 writes blueprints)*
- **Owns:** `shaders/*.gdshader`, `assets/textures/world/*`, `assets/models/world/*`, `scenes/world/landmarks/*.tscn`, `scripts/world/time_of_day_bus.gd`, `docs/CREDITS.md`
- **Tasks:**
  1. **Source & Credit CC0 PBR Textures & Props (as needed):** Download/integrate CC0 photo-scanned PBR materials (ambientCG / Poly Haven: asphalt, limestone, weathered stucco, gravel ballast, concrete, steel) and CC0 low-poly street/traffic/pedestrian assets (Kenney / Quaternius). Log every asset in `docs/CREDITS.md`.
  2. Author GL-Compatibility shaders: `water_seafront.gdshader` (opaque vertex-depth-baked + gentle wave displacement), `alexandria_facade.gdshader` (`CUSTOM0` via `varying flat vec4`, PBR normal/roughness, Alexandrian stucco/shutters/balconies + `tod_night_factor` lit windows), `lamp_cone_add.gdshader`, `catenary_wire.gdshader`.
  3. Assemble `2048×2048` PBR Albedo/Normal/ORM Alexandrian facade trim-sheets, road/rail/ballast, Corniche limestone, and bilingual Arabic/English station sign textures calibrated to `visual_reference_brief.json`.
  4. Build/adapt modular prop kit meshes (center twin-cantilever mast, side mast, **manual track-switch ground lever stand**, traffic-officer kiosk/post, bollard, `0.60 m` Corniche parapet pier, concrete tetrapod, date palm, vintage double-arm Corniche lantern, highway pole, shopfront awning, wrought-iron balcony module, rooftop water tank/AC). *(Do NOT create automated tram traffic light poles.)*
  5. Assemble bespoke hero landmarks (`raml_station_terminal.tscn`, `el_qaed_ibrahim_mosque.tscn`, `cecil_hotel_arcade.tscn`, `azarita_station_shelter.tscn`) calibrated to `visual_reference_brief.json` with `night_emissive_surfaces`.
- **Exit Gate:** `H:\Tools\Godot_v4.8-stable_win64_console.exe --headless` loads all shaders, textures, props, and landmarks under `gl_compatibility` with `0` errors; `docs/CREDITS.md` lists all third-party CC0 assets.

### Phase 3 — World Contract & Segment Synthesizer Agent
- **Owns:** `scripts/world/*.gd`, `scenes/world/segments/*.tscn`, `scenes/world/alexandria_world.tscn`, `scenes/main.tscn` (world mount only)
- **Tasks:**
  1. Implement `TrackGraphManager`, `TrackSwitch`, `ManualSwitchLever` (interactable by driver or switchman NPC, animating both lever arm and rail point blades), `StationZone`, `TrafficOfficerController` (coordinates road-car stop-bars and hand gestures while leaving tram movement to driver discretion), `EnvironmentRig`, `CorridorStreamer`, and `TimeOfDayBus` (register autoload + shader globals in `project.godot`).
  2. Run Godot headless builder (`H:\Tools\Godot_v4.8-stable_win64_console.exe --headless --script res://scripts/world/gen/build_segment.gd -- --segment <seg_id>`) executing Passes **A → F** per `TARGET_SEGMENT`:
     - Dual-key suppress OSM buildings matching `landmarks.json`.
     - Batch terrain, roads, rails, wires, and 3D-detailed buildings (with balconies/cornices/colonnades) into `80–120 m` `ArrayMesh` chunks (`<= 4` materials/chunk).
     - Populate per-segment `MultiMeshInstance3D` containers with explicit `custom_aabb` and `VISIBILITY_RANGE_FADE_DISABLED` + hysteresis margins.
     - Generate clean `StaticBody3D` colliders on **Layer 1 (`WorldStatic`)** and **Layer 5 (`CameraBlocker`)** (excluding thin wires/poles/foliage from `CameraBlocker`), and platform/sidewalk walk colliders for **Layer 4 (`TrafficAndNPC`)**.
     - Wire `StationZone`, `TrackSwitch` + `ManualSwitchLever`, and `TrafficOfficerController` crossing zones on **Layer 3 (`TramSensors`)** and **Layer 4 (`TrafficAndNPC`)**.
  3. Mount active segments in `alexandria_world.tscn` without modifying untouched existing segments.
- **Exit Gate:** Headless scene load reports `0` errors/warnings; all stations (`raml_station`, `qaed_ibrahim`, `azarita`), 7 switches with manual levers, and traffic-officer crossing controllers resolve via `TrackGraphManager`.

### Phase 4 — Automated 5-Gate QA Verifier Agent (Self-Healing Loop)
- **Owns:** `scripts/world/qa/*.gd`, `assets/map_data/qa/qa_report_<seg_id>.json`, `assets/map_data/qa/screenshots/*.png`
- **Tasks:**
  1. Run via `H:\Tools\Godot_v4.8-stable_win64_console.exe`:
     - **Gate 1:** `0.5 m` dynamic clearance sweep (`>= 1.80 m` solid, `>= 1.95 m` poles, `>= 2.20 m` buildings, wire `[5.50, 6.00 m]`).
     - **Gate 2:** Spline continuity & cross-segment seam delta (`<= 5 mm`, `<= 0.25°`).
     - **Gate 3:** Platform gap `[0.05, 0.15 m]`, overpass elevation, zero suppressed OSM Z-fighting, Scene Contract.
     - **Gate 4:** `gl_compatibility` light/draw/tri budget (`< 8` lights/AABB, `0` shadowed Omni/Spot, main draws `< 260`, visible tris `< 950k`).
     - **Gate 5:** Day (`15:30`) & Evening (`19:45`) renders from **all 3 gameplay cameras** (**Driver Cab `TOR + 2.35 m`**, **Chase `SpringArm3D`**, and **Orbit**) at every station & hero landmark — verifying zero camera clipping, clean windshield sightlines to switch levers/traffic officers/mosque/seafront, and visual fidelity cross-checked against `docs/references/` photos!
  2. If ANY gate FAILS, route a concise defect ticket ONLY to the owning phase (Phase 1, 2, or 3) for up to **2 automated repair iterations**. If still failing after 2 iterations, halt and escalate the JSON report + screenshots to the user.

---

## 4. EXPANSION PROTOCOL (ADDING A NEW STATION LATER)
To add **El Shahid Mustafa Zayan → El Shoban El Muslmen → El Shatby** (or **El Gamaa**):
1. Append the stations & `seg_03_azarita_to_el_shatby` (`boundary_in.inherit_from_segment = "seg_02_qaed_ibrahim_to_azarita"`) to `route_manifest.json`.
2. Add new hero overrides (e.g., `bibliotheca_alexandrina` `way 97409601` + Planetarium `way 157879323`) to `landmarks.json` (and any new reference photos to `docs/references/`).
3. Re-run this prompt with `EXECUTION_MODE = append_segment` and `TARGET_SEGMENTS = ["seg_03_azarita_to_el_shatby"]`. Existing segments (`seg_00..seg_02`) and all `scripts/tram/*` files stay READ-ONLY.

---

## 5. FINAL DELIVERABLE FORMAT
Return:
1. Generated segments table (chainages, track lengths, switches, crossings, seam deltas).
2. 5-Gate QA matrix (`PASS`/`FAIL` with exact min clearance, platform gap min/max, peak frustum draw calls, visible tris, max lights overlapping any single mesh).
3. Paths to `alexandria_world.tscn`, `qa_report_*.json`, and Day/Night cab-view screenshots (with reference-photo fidelity notes).
```

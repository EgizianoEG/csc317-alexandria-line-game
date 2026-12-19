# Development and validation

## Set up the project

Use Godot 4.8 Standard. The checked-in project uses Forward Plus and caps play at 40 FPS. Open the repository containing `project.godot`. On the development PC this is `H:\Development\csc317-alexandria-line-game`. A checkout anywhere else works with the same relative paths.

For CLI work, open PowerShell 7 in the project root. Install Python 3 for the map checks. Copy `.env.example` to `.env` if you want local tool paths. Keep this local file out of Git. Set the console executable explicitly or read it from your local configuration.

```powershell
$godot = ((Get-Content .env | Select-String '^GODOT_CONSOLE_BIN=').Line -split '=',2)[1]
& $godot --headless --editor --path . --quit
& $godot --path .
```

For a lower-cost rendering check use `& $godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720`. Godot may report unsupported Forward Plus effects in this mode. Record the renderer, resolution and hardware when comparing FPS.

## Where changes belong

| Responsibility | Files |
| --- | --- |
| Boot, menu pause, train selection, cameras and station events | [scenes/main.tscn](../scenes/main.tscn), [scripts/main.gd](../scripts/main.gd) |
| Vehicle geometry, fleet assembly and crossover meshes | [scripts/procedural](../scripts/procedural) |
| Movement, routing, doors, station detection body and horn | [scripts/tram](../scripts/tram) |
| Departure controls, HUD, scoring and result overlays | [scripts/ui](../scripts/ui) |
| Authored maps and shared resources | [scenes/world](../scenes/world), [assets/models/world](../assets/models/world) |
| Segment generation and map validation | [scripts/world/gen](../scripts/world/gen), [tools/map_compiler](../tools/map_compiler) |
| Compact gameplay bake and regression tests | [tools/east](../tools/east) |

### Editing the train and screens

Open [BlueTram.tscn](../scenes/tram/BlueTram.tscn) to see the consist. Open FrontCar, MiddleCar or RearCar from its scene icon to edit a car. For example, select DriverCab > DriverSeat > Cushion in FrontCar, then use Transform > Scale or the move tool. To change a mesh resource or its material for one part, make that resource unique first. A Material Override also works for individual pieces. The curved shell and trim use ArrayMesh surfaces.

The track controls the car and bogie pivots during play. Edit wheel children for permanent offsets. Move an entire door group to shift its four leaves together. Keep the two bogie names, car instance names and fold partner paths intact. The game animates from the saved closed pose. Marked primitives are batched by parent and mesh at startup. Clear the batch_at_runtime metadata flag on a piece if it needs to stay individually addressable during play.

Open [DepartureMenu](../scenes/ui/DepartureMenu.tscn), [DrivingHUD](../scenes/ui/DrivingHUD.tscn) or [TripResult](../scenes/ui/TripResult.tscn) in the 2D editor. Edit container spacing, minimum sizes and theme overrides there. Keep control paths and live tokens such as {speed}, {route}, {score} and {reason}. Notification text is a preview. Actual messages come from gameplay.

Save and press F5. The Main node in scenes/main.tscn exposes **Editable Scenes** with the scene assignments and independent **Procedural Tram** and **Procedural UI** switches. Both switches default to off. Turn either on to use its builder for that run after saving Main.

To regenerate defaults, run the following from the project root after the first import.

~~~powershell
& $godot --headless --path . --script tools/export_editable.gd
~~~

The exporter writes three cars and three UI scenes to generated_defaults and refuses to overwrite an existing output folder. Compare these copies with your edits before adopting changes. BlueTram.tscn remains the assembly for the three cars.

### Lifecycle

1. The main scene loads the compact world, indexes track paths, builds three interactive cars and positions the two parked sets. The menu pauses the tree before the timetable advances.
2. Starting a departure exchanges the active and parked representations. The selected bay becomes the route origin. The occupancy table protects the other two tracks. The Raml station sensor follows the chosen track.
3. The driver advances the consist along the directed blocks in `rail_network.gd`. Positive IDs follow authored curves and negative IDs traverse them backwards. The occupied spans remain available until the last car clears the points. The renderer samples the same crossover geometry.
4. The bogies follow rail height. The car bodies stay level at 4.255 m. The middle car carries the station detector. Its events reach the controller, which updates doors, score and HUD. Every doorway has two hinged pairs.
5. The result screen pauses the tree. A win permits free driving. The driver can recover from a free-drive impact with the turnout request cleared. Play again reloads the scene.

Inspect the **Remote** scene tree during F5. Look under `FrontCar`, `MiddleCar`, `RearCar`, `TramDriver`, `DrivingHUD`, `FoldingDoors` under the front car, and `StationDetector` under the middle car. The cab camera moves to the active cab when R is pressed. Keep node paths synchronized with gameplay tests and the visual audit.

## Tram sound

[TramAudio](../scripts/tram/tram_audio.gd) mixes continuous motion layers with positional impacts on the six bogies. It uses the occupied track spans for actual junctions. The door controller signals movement and final position separately so the latch follows the panels even after a reversal.

Six stereo WAVs in `docs/references/audios/` supply the double horn, door closing and latch, two junction impacts, wheel rumble, braking and cab motor tone. The renderer trims, filters and downmixes the recordings. It crossfades the loops and adds harmonics to the cab sample. The motor follows a 205–384 Hz reference range across playable speeds. The speed mapping is approximate because the recording has no speed telemetry. Door opening and the bell use synthesis. The brake loop uses the final 7.86 to 9.10 second section to skip the earlier horn.

Run `python -B tools/audio/render_tram.py` from the project root with the six source WAVs present, then let Godot reimport the results. The renderer uses the Python standard library. Playback uses only the rendered files in `assets/audio/tram/`. Run `tools/east/audio_check.gd` in the gameplay suite and listen in both cabs and exterior views after mixing changes.

## Edit and rebuild

For a driving rule, edit the appropriate script and run the gameplay suite. For a car body change, edit the procedural car builder. Keep door hinges, wheel positions, cab eyes, coupler offsets and collision limits consistent. Runtime-generated car parts are recreated on launch.

For streets, platforms and buildings, open only the relevant editable source scenes. Follow [Raml editing](RAML_EDITING.md) and [Eastern editing](EAST_EDITING.md) for object pivots and Blender publishing. Because of performance and hardware resource limitations (in addition to the submission deadline), the playable snapshot lowers visual detail and merges finalized objects into a single uneditable mesh after accepting their final look, making the source world much heavier than the playable snapshot. Save individual scene edits before rebaking. Seed tools with `--publish` can replace manual work.

If segment inputs or mounts changed, regenerate the affected wrappers first. This example regenerates all three. Omit this first command for a simple source-mesh rebake.

```powershell
& $godot --headless --path . --script res://scripts/world/gen/build_segment.gd -- --all --build-world
& $godot --headless --path . --script res://tools/east/bake_preview.gd
git status --short
```

Review changes to generated resources and the three `.scn` files under `scenes/world/preview`. Keep the corresponding source changes alongside them. Avoid hand-editing the binary snapshots. The [map generation workflow](MAP_GENERATION_E2E_WORKFLOW.md) covers the upstream data pipeline.

Qaed Ibrahim has one 41.4 m Bahri boarding edge. The source generator extends the platform toward the loop throat. The runtime controller adjusts the detection volume from the original placement anchor. Keep these synchronized when moving the platform. The two Azarita decks share a runtime sensor that follows the served track.

## Verify separately

Run these commands in PowerShell from the project root. The script uses a fresh Godot process for each check.

```powershell
./tools/verify.ps1 -Godot $godot -Suite Editor
./tools/verify.ps1 -Godot $godot -Suite Gameplay
git diff --check
```

The editor suite imports the project, boots the main scene, parses the visual audit, loads the scripts under `scripts/` and `tools/`, checks key runtime node paths and runs the compiled-map verifier. Gameplay runs the station inspection, preview clearance sweep, network cases, turnout cases, departure selection, tram audio and free-drive recovery. A warning, error, nonzero exit or missing success message fails verification. For an individual check, for example, run `& $godot --headless --path . --script res://tools/east/network_check.gd`.

### Manual release check

- At 960 × 540 and the intended demo resolution, confirm that all three selections and both buttons fit. Wait before starting and check the timetable remains paused.
- Drive each departure, inspect opening doors and check the opposite side stays shut. Reopen within 20 seconds to check the cooldown.
- Check the Raml crossover, Qaed loop and both Azarita transitions in cab and external views. Check that the train stays level, follows the rails and clears fences. Repeat with the opposite cab.
- Check a successful run, an invalid turn and a parked-tram impact. Repeat the incident in free drive and verify that resuming works.
- Capture FPS in the densest view. Headless clearance and memory measurements do not establish rendering performance. The optional rendered audit in `scripts/world/qa/render_qa_views.gd` writes screenshots and QA reports. Review the resulting Git diff before committing.

## Troubleshooting and handoff

- **Missing classes or dependencies** — finish the editor import first. Check the first parser error, then the path and the paired `.gd.uid` file.
- **Old map still visible** — confirm the source scene was saved and the compact world rebaked in the correct checkout.
- **Cannot accelerate** — wait for the doors to close fully, check the active cab and dismiss the menu or result screen.
- **Shutdown leaks after an add-on update** — run `& $godot --headless --editor --path . --quit --verbose`. The local road generator changes make the connection helper reference counted and give lane-divider nodes a parent. Recheck those fixes when upgrading the add-on.
- **Before sharing** — keep generated caches, private tool paths and scratch renders out of commits. Review `git status -sb` and `git diff --cached --stat`. Preserve the original history of Toqa Mohsen's commit with `git merge-base --is-ancestor d95e6ca main` (exit code 0). Avoid squashing away that commit when publishing.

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
| Fleet assembly and crossover meshes | [scripts/procedural](../scripts/procedural) |
| Movement, routing, doors, station detection body and horn | [scripts/tram](../scripts/tram) |
| Departure controls, HUD, scoring and result overlays | [scripts/ui](../scripts/ui) |
| Authored maps and shared resources | [scenes/world](../scenes/world), [assets/models/world](../assets/models/world) |
| Segment generation and map validation | [tools/world/gen](../tools/world/gen), [tools/map_compiler](../tools/map_compiler) |
| Compact gameplay bake and regression tests | [tools/east](../tools/east) |

### Editing the minimal demo

Edit the three cars under scenes/tram and the screens under scenes/ui. Main instantiates those saved scenes directly. The offline tools/blue_car.gd builder and tools/export_editable.gd can recreate car defaults under generated_defaults without overwriting the saved cars.

The driver follows the Bahri curves until the single Azarita switch. E requests Qibly and Q restores Bahri before the nose reaches the switch. Each bogie inherits its car’s heading. PassengerDoors toggles panel visibility immediately. The recordings run independently. Each required platform counts once, in order.

## Edit and rebuild

For a driving rule, edit the appropriate script and run the gameplay suite. For a car body change, edit the saved scene and preserve node names, door partner paths and side metadata.

For streets, platforms and buildings, open only the relevant editable source scenes. Follow [Raml editing](RAML_EDITING.md) and [Eastern editing](EAST_EDITING.md) for object pivots and Blender publishing. Because of performance and hardware resource limitations (in addition to the submission deadline), the playable snapshot lowers visual detail and merges finalized objects into a single uneditable mesh after accepting their final look, making the source world much heavier than the playable snapshot. Save individual scene edits before rebaking. Seed tools with `--publish` can replace manual work.

If segment inputs or mounts changed, regenerate the affected wrappers first. This example regenerates all three. Omit this first command for a simple source-mesh rebake.

```powershell
& $godot --headless --path . --script res://tools/world/gen/build_segment.gd -- --all --build-world
& $godot --headless --path . --script res://tools/east/bake_preview.gd
git status --short
```

Review changes to generated resources and the three `.scn` files under `scenes/world/preview`. Keep the corresponding source changes alongside them. Avoid hand-editing the binary snapshots. The [map generation workflow](MAP_GENERATION_E2E_WORKFLOW.md) covers the upstream data pipeline.

Qaed Ibrahim has one 41.4 m Bahri boarding edge. The source generator extends the platform toward the loop throat. The runtime controller adjusts the detection volume from the original placement anchor. Keep these synchronized when moving the platform. The two Azarita decks share a runtime sensor that follows the served track.

## Verify separately

Run tools/verify.ps1 with -Suite All and the path to Godot in -Godot. The demo test checks both exits, fixed bogie orientation, platform-side doors, audio triggers, cameras and a missed departure. Also play once with sound and check the FPS display on the presentation laptop.

# Editing Qaaed Ibrahim and Azarita

## Compact play scene

Use main.tscn for normal editing and play. It loads preview_world.tscn with three compiled scene files. For individual edits open only the relevant source scene under raml or east. The full alexandria_world.tscn loads all source nodes and is expensive to open. The preview is a snapshot. After source edits, run the bake and preview check below. Never hand-edit the generated .scn files.

The pre-villa [compact audit](east_views/compact.json) peaked at 1,397 draws and 1,109,763 primitives across 30 cameras and presets. This still exceeds both targets. The 46 street views here show the compact scene. Software rendering cannot establish APU stability. Headless main scene measurements on this machine changed from 31,404 to 4,175 nodes, 407 to 322 MiB of engine static memory and 4.70 to 0.84 seconds to load and reach two physics frames. These are single runs and exclude GPU memory.

The preview shares repeated parts, batches paving by finish and area, and combines sidewalk collision surfaces. Small details use shorter visibility distances. Cars, fences and fig crowns switch to simpler versions around 62 m from their group center. Sun shadows use two splits over 100 m. Play is capped at 40 FPS. This limits workload when the machine can exceed 40 FPS. Source meshes retain their detail.

Open [main.tscn](../scenes/main.tscn) to drive the preview. F2 jumps to the Qaaed Ibrahim approach and F3 to Azarita. Use 1, 2 and 3 for cab, chase and orbit views. T toggles day and evening. W and S adjust speed through zero. Space stops. The preview follows the continuous Bahri route between Raml and Azarita in both directions, stopping at the outer ends. The turnaround and branching switches are outside this route.

## Scene guide

Open the [Qaaed segment](../scenes/world/segments/seg_01_raml_to_qaed_ibrahim.tscn) or [Azarita segment](../scenes/world/segments/seg_02_qaed_ibrahim_to_azarita.tscn) for context. Save edits to the child scenes in [scenes/world/east](../scenes/world/east). The segment builder replaces the wrappers on each build.

| Child scene | What to edit |
| --- | --- |
| [mosque.tscn](../scenes/world/east/mosque.tscn) | Hall, dome, entrance screens, arches, stairs, minaret, dials and balconies. |
| [street_01.tscn](../scenes/world/east/street_01.tscn) | Plaza, forecourt garden, palms, loop island, asphalt, street edges, lighting, parked vehicles and power supports. |
| [street_02.tscn](../scenes/world/east/street_02.tscn) | Champollion, crossing markings, Dental College frontage, shops, apartments, street edges and supports. |
| [rail_01.tscn](../scenes/world/east/rail_01.tscn) and [rail_02.tscn](../scenes/world/east/rail_02.tscn) | Five editable rail paths, sleeper mounts, wire offsets and surface materials. The same curves drive the visual track and preview. |
| Qaaed [Bahri](../scenes/world/east/station_qaed_ibrahim_bahri.tscn) | Single island stop with curved apron, coping, shelter and kiosk. |
| Azarita [Qibly](../scenes/world/east/station_azarita_qibly.tscn) and [Bahri](../scenes/world/east/station_azarita_bahri.tscn) | Deck tiles, coping stones, roof, piers, windows, grilles, benches and signs. |

### Move a curb or lamp

Select a Path3D under Edges. Its Curve3D defines the shared pavement edge. Move a point or handle to reshape it. Adjacent curb and paving sections share their end vertices. Anchors retain a fraction along the path. The street script updates their positions and collision shapes.

To move one lamp, edit the Lamp child under Light0. For example, set its local X to 0.30 m. The next curve edit preserves that offset. The same rule applies to the FicusNitida and Panel children. Keep the parent anchor for automatic alignment. Use Make Unique before changing one shared mesh or finish.

Keep striped road curbs against a sidewalk, fence or planted plaza. Keep a single paving surface up to the shopfront. Use Ficus nitida at the frontage and reserve palms for gardens, the turnaround island and the waterfront. Keep the mosque garden free of internal fence rows.

At eastern street openings the path metadata `returns` stores the start radius, end radius and sidewalk side. The paving and curb share the bend. Zero radius keeps an end straight at joins. Generated roads build the raised walk and curb together and omit the pair at obstructions. Rebuild the segments after editing tracks so lane paint and generated curbs clear the new track beds. Keep crossing stripes off the tracks.

Street curves stop at openings. An edit that changes a junction also needs a check of the adjacent curve ends, asphalt, crossing paint and building entrances. These are separate objects. The editor does not automatically resolve new conflicts. Run the checks below after changes.

### Change the tracks or station locations

From Qaaed toward Shatby, the order is **Qibly at Dental College → Champollion → Bahri**. The approved order supersedes the old 157 m spacing. The compiler now measures along each track from its own anchor. Azarita centers are provisionally 36 m from the crossing on opposite sides. Both Azarita decks are 48 × 2.8 m. Qaaed has one Bahri stop between the loop palms and the through track. The 21 m boarding edge uses metres 70–91 of the modeled track. Its ends recede up to 6.7 cm for tram clearance. The apron curves toward the island. The entire turnaround is embedded in asphalt. There is no crossing at this stop.

Edit the curved coping, landing and two steps under Platform/WestEnd and Platform/EastEnd at Qaaed and Azarita. Raml has a single lower tread at the open end of each platform in [platform_ends.tscn](../scenes/world/raml/platform_ends.tscn). Its west end meets the plaza at grade.

Use [compile_map.py](../tools/map_compiler/compile_map.py) for persistent stop locations. The [mount code](../scripts/world/east/mount.gd) reads the compiled centers and normals. Qaaed has one detection volume and Azarita has two. Treat the street origin and track origin separately. Street coordinates start at world (349.392, 4.166, −215.122) and follow the Bahri tangent. Rail paths use map X/Z at a base altitude of 4.166 m.

At crossings, rail heads sit flush with the asphalt apart from a small rendering offset. Between station curbs and fences, the rails rise to 4.255 m over exposed sleepers. Azarita has vegetation between the rails. Adjust a Tie child’s Sleeper for individual offsets. Wire offsets move individual contact points. Check supports under Power, junctions, platforms and road heights after rail edits. Keep both sides of segment joins aligned. A map compile alone does not rewrite the authored curves.

### Publish Blender details

- [Mosque library](../assets/models/world/east/mosque/source/mosque_parts.blend) exports each selected object by its name.
- [Station library](../assets/models/world/east/station/source/platform_parts.blend) exports the full collection of each selected part. For example, edit a single crossbar in the fence collection.
- Save the source, then run the embedded Publish_selection.py text in Blender. Keep the existing object or collection name and pivot. Godot reimports the OBJ. Shared copies receive the change. For a single variation, publish a separately named copy and assign it only to that node.

The scripts in tools/east seed the initial layouts. Running them with --publish or --reset can replace manual work. The normal build below preserves the source scenes and libraries. Runtime batching keeps separate editor objects and collision bodies.

## Rebuild and verify

Run from the repository root in PowerShell with Godot 4.8 configured in .env.

~~~powershell
$godot = ((Get-Content .env | Select-String '^GODOT_CONSOLE_BIN=').Line -split '=',2)[1]
& $godot --headless --path . --script res://scripts/world/gen/build_segment.gd -- --segment seg_01_raml_to_qaed_ibrahim --segment seg_02_qaed_ibrahim_to_azarita
& $godot --headless --path . --script res://tools/east/bake_preview.gd
& $godot --headless --path . --script res://tools/east/preview_check.gd
foreach ($check in 'scripts/world/east/rail_check','scripts/world/east/street_check','tools/east/station_check','tools/east/mosque_review','scripts/world/raml/rail_check','scripts/world/raml/review','scripts/world/qa/run_qa_gates') {
    & $godot --headless --path . --script "res://$check.gd"
    if ($LASTEXITCODE) { throw "Check failed in $check" }
}
& $godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --script res://scripts/world/east/review.gd
~~~

The review writes 38 views to .godot/east_views. The full [camera audit](../scripts/world/qa/render_qa_views.gd) uses the same window settings and 30 standard views. The assembly uses the world lighting rig alone. The preview sun remains in the standalone Raml scene.

## Evidence and limits

| Review | Day | Evening |
| --- | --- | --- |
| Bahri sites | [Overview](east_views/bahri_plots_day.jpg) | [Mosque road](east_views/mosque_road_day.jpg) |
| Bahri villa | [Plaza](east_views/villa_day.jpg) | [Raised plaza](east_views/garden_evening.jpg) |
| Platform ends | [Raml](east_views/terminal_day.jpg) | [Qaaed](east_views/station_evening.jpg) |
| Sidewalk bend | [Champollion](east_views/corner_day.jpg) | [Champollion](east_views/corner_evening.jpg) |
| Raml junction | [Approach](east_views/junction_day.jpg) | [Sidewalk corner](east_views/return_day.jpg) |
| Raml | [Cinema corner](east_views/cinema_day.jpg) | [Cinema evening](east_views/cinema_evening.jpg) |
| Streets | [Mosque junction](east_views/north_day.jpg) | [Shared sidewalk](east_views/sidewalk_day.jpg) |
| Island | [Stop placement](east_views/island_day.jpg) | [Stop evening](east_views/island_evening.jpg) |
| Mosque | [Western approach](east_views/mosque_day.jpg) | [Plaza](east_views/plaza_evening.jpg) |
| Loop | [Aerial](east_views/loop_day.jpg) | [Return](east_views/qaed_return_evening.jpg) |
| Qaaed | [Platform](east_views/station_day.jpg) | [Platform](east_views/station_evening.jpg) |
| Azarita | [Shelter](east_views/shelter_day.jpg) | [Shelter](east_views/shelter_evening.jpg) |
| Champollion | [Aerial](east_views/champollion_day.jpg) | [Crossing](east_views/crossing_evening.jpg) |

The [mosque photos](references/El%20Qaed%20Ibrahim%20Mosque/) and [Azarita photos](references/Azarita%20Station/) guide proportions. The architecture is an interpretation. The four clock faces, trim, garden boundaries, platform lengths, opposing shelters, Dental College facade and shop signs need closer survey evidence. The eastern world currently ends beyond Azarita.

The four static gates passed. Checks covered 7,216 eastern gauge samples, 1,173 gap samples (7.93–14.64 cm), 2,327 tram body positions, boarding strips, paint clearance at crossings, portal access, curb joins and edit persistence. The sweep uses a 16.5 × 2.6 m body with 9.2 m bogie spacing. It samples each edge separately and cannot prove clearance for arbitrary future edits or every path through a switch. Raml retained its 24 m plaza, 4,996 gauge samples and 110 fence checks.

### Performance remains open

The historical [baseline](east_views/baseline.json) and [updated audit](east_views/audit.json) use Godot 4.8 Compatibility at 1280 × 720. Each column shows the maximum across the corresponding cameras and time presets. The two eastern locations became more expensive even though the route-wide peaks fell. The lighting correction also affects this comparison.

| Views | Draw calls before | Draw calls after | Primitives before | Primitives after |
| --- | ---: | ---: | ---: | ---: |
| Qaaed | 2,380 | 3,883 | 1,564,033 | 1,809,804 |
| Azarita | 998 | 2,550 | 1,167,929 | 1,288,693 |
| Full route | 7,702 | 5,062 | 1,845,147 | 1,809,804 |

The earlier [30-view audit](east_views/repairs.json) peaked at 5,061 draw calls and 1,969,704 primitives. Both exceed the revised limits of 299 and 1,092,500. Godot used ANGLE with Microsoft Basic Render Driver. This run cannot predict hardware frame rates. Prioritize distance-based detail for the skyline, railings and repeated facade parts. Keep the individual source objects available for editing.

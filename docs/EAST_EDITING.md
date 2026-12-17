# Editing Qaaed Ibrahim and Azarita

Open [main.tscn](../scenes/main.tscn) to drive the preview. F2 jumps to Qaaed Ibrahim and F3 to Azarita. Use 1, 2 and 3 for cab, chase and orbit views. T toggles day and evening. The preview follows one track at a time. This work covers exterior geometry and leaves driving and switch logic unchanged.

## Scene guide

Open the [Qaaed segment](../scenes/world/segments/seg_01_raml_to_qaed_ibrahim.tscn) or [Azarita segment](../scenes/world/segments/seg_02_qaed_ibrahim_to_azarita.tscn) for context. Save edits to the child scenes in [scenes/world/east](../scenes/world/east). The segment builder replaces the wrappers on each build.

| Child scene | What to edit |
| --- | --- |
| [mosque.tscn](../scenes/world/east/mosque.tscn) | Hall, dome, entrance screens, arches, stairs, minaret, dials and balconies. |
| [street_01.tscn](../scenes/world/east/street_01.tscn) | Plaza, forecourt garden, palms, loop island, asphalt, street edges, lighting, parked vehicles and power supports. |
| [street_02.tscn](../scenes/world/east/street_02.tscn) | Champollion, crossing markings, Dental College frontage, shops, apartments, street edges and supports. |
| [rail_01.tscn](../scenes/world/east/rail_01.tscn) and [rail_02.tscn](../scenes/world/east/rail_02.tscn) | Five editable rail paths, sleeper mounts, wire offsets and surface materials. The same curves drive the visual track and preview. |
| Qaaed [Qibly](../scenes/world/east/station_qaed_ibrahim_qibly.tscn) and [Bahri](../scenes/world/east/station_qaed_ibrahim_bahri.tscn) | Deck tiles, coping stones, shelter, columns, bins, kiosks, gates and signs. |
| Azarita [Qibly](../scenes/world/east/station_azarita_qibly.tscn) and [Bahri](../scenes/world/east/station_azarita_bahri.tscn) | Deck tiles, coping stones, roof, piers, windows, grilles, benches and signs. |

### Move a curb or lamp

Select a Path3D under Edges. Its Curve3D defines the shared pavement edge. Move a point or handle to reshape it. Adjacent curb and paving sections share their end vertices. Anchors retain a fraction along the path. The street script updates their positions and collision shapes.

To move one lamp, edit the Lamp child under Light0. For example, set its local X to 0.30 m. The next curve edit preserves that offset. The same rule applies to the Palm and Panel children. Keep the parent anchor for automatic alignment. Use Make Unique before changing one shared mesh or finish.

Street curves stop at openings. An edit that changes a junction also needs a check of the adjacent curve ends, asphalt, crossing paint and building entrances. These are separate objects. The editor does not automatically resolve new conflicts. Run the checks below after changes.

### Change the tracks or station locations

From Qaaed toward Shatby, the order is **Qibly at Dental College → Champollion → Bahri**. The approved order supersedes the old 157 m spacing. The compiler now measures along each track from its own anchor. Azarita centers are provisionally 36 m from the crossing on opposite sides. Qaaed Qibly has extra room for tram overhang at the bend. The platform decks are 48 × 2.8 m.

Use [compile_map.py](../tools/map_compiler/compile_map.py) for persistent stop locations. The [mount code](../scripts/world/east/mount.gd) reads the compiled centers and normals. Each station keeps one ID and two detection volumes. Treat the street origin and track origin separately. Street coordinates start at world (349.392, 4.166, −215.122) and follow the Bahri tangent. Rail paths use map X/Z at a base altitude of 4.166 m.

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
foreach ($check in 'scripts/world/east/rail_check','scripts/world/east/street_check','tools/east/station_check','tools/east/mosque_review','scripts/world/raml/rail_check','scripts/world/raml/review','scripts/world/qa/run_qa_gates') {
    & $godot --headless --path . --script "res://$check.gd"
    if ($LASTEXITCODE) { throw "Check failed in $check" }
}
& $godot --path . --rendering-method gl_compatibility --windowed --resolution 1280x720 --script res://scripts/world/east/review.gd
~~~

The review writes 22 views to .godot/east_views. The full [camera audit](../scripts/world/qa/render_qa_views.gd) uses the same window settings and 30 standard views. The assembly uses the world lighting rig alone. The preview sun remains in the standalone Raml scene.

## Evidence and limits

| Review | Day | Evening |
| --- | --- | --- |
| Mosque | [Western approach](east_views/mosque_day.jpg) | [Plaza](east_views/plaza_evening.jpg) |
| Loop | [Aerial](east_views/loop_day.jpg) | [Return](east_views/qaed_return_evening.jpg) |
| Qaaed | [Platform](east_views/station_day.jpg) | [Platform](east_views/station_evening.jpg) |
| Azarita | [Shelter](east_views/shelter_day.jpg) | [Shelter](east_views/shelter_evening.jpg) |
| Champollion | [Aerial](east_views/champollion_day.jpg) | [Crossing](east_views/crossing_evening.jpg) |

The [mosque photos](references/El%20Qaed%20Ibrahim%20Mosque/) and [Azarita photos](references/Azarita%20Station/) guide proportions. The architecture is an interpretation. The four clock faces, trim, garden boundaries, platform lengths, opposing shelters, Dental College facade and shop signs need closer survey evidence. The eastern world currently ends beyond Azarita.

The four static gates passed. Checks covered 7,216 eastern gauge samples, 1,924 gap samples (7.97–8.06 cm), 2,326 tram body positions, boarding strips, marked crossings, portal access, curb joins and edit persistence. The sweep uses a 16.5 × 2.6 m body with 9.2 m bogie spacing. It samples each edge separately and cannot prove clearance for arbitrary future edits or every path through a switch. Raml retained its 24 m plaza, 4,996 gauge samples and 110 fence checks.

### Performance remains open

The [baseline](east_views/baseline.json) and [updated audit](east_views/audit.json) use Godot 4.8 Compatibility at 1280 × 720. Each column shows the maximum across the corresponding cameras and time presets. The two eastern locations became more expensive even though the route-wide peaks fell. The lighting correction also affects this comparison.

| Views | Draw calls before | Draw calls after | Primitives before | Primitives after |
| --- | ---: | ---: | ---: | ---: |
| Qaaed | 2,380 | 3,883 | 1,564,033 | 1,809,804 |
| Azarita | 998 | 2,550 | 1,167,929 | 1,288,693 |
| Full route | 7,702 | 5,062 | 1,845,147 | 1,809,804 |

The live audit fails the targets of fewer than 260 draw calls and 950,000 primitives. Prioritize distance-based detail for the skyline, railings and repeated facade parts. Keep the individual source objects available for editing.

# From Raml to Qaed Ibrahim Mosque and Azarita

**Implementation update.** Start with [Editing Qaaed Ibrahim and Azarita](EAST_EDITING.md) for the mounted scenes, Blender libraries, current track surfaces, platform order and verification. The notes below describe the earlier generated layout and its limitations.

Updated 15 December 2026. This handoff covers the current local Godot project. The next focus is Qaed Ibrahim Mosque, Azarita and their surroundings. The recent reconstruction covered Raml. Both eastern areas already have generated scenes and preliminary models.

## Start here in the next chat

> Read this handoff and [the Raml editing guide](RAML_EDITING.md). Inspect the reference photos, current Godot scenes and compiled map before changing geometry. Start with Qaed Ibrahim Mosque, its plaza, tram loop and street connections, then follow the tracks east to Azarita and the Champollion crossing. Show the existing layout and flag discrepancies for review. Preserve the completed Raml precinct and its connections. Carry forward independently editable Godot objects and Blender source meshes. Keep the focus on environment and geometry. Functional routing was deferred.

Use the **same local workspace**. Many project assets, scripts and generated scenes were already untracked, and several tracked files had local changes. Check `git status --short` before editing. A fresh clone may lack the actual working scenes. Keep local changes intact. Tool paths are configured in the local `.env` under `GODOT_CONSOLE_BIN` and `BLENDER_BIN`. The previous work used Godot 4.8 and Blender 5.3.

## Inspect the eastern precincts

Run [main.tscn](../scenes/main.tscn). **F1** returns to Raml, **F2** jumps to the mosque approach and **F3** to Azarita. **1 / 2 / 3** select cab, chase and orbit views. **T** switches between day and evening. The preview follows a single edge. Use separate camera placements to inspect the entire loop and side streets.

| Area | Existing files and map anchors | First checks |
| --- | --- | --- |
| Qaed Ibrahim | [Segment 01](../scenes/world/segments/seg_01_raml_to_qaed_ibrahim.tscn) spans route distances 165–410 m. [Mosque scene](../scenes/world/landmarks/el_qaed_ibrahim_mosque.tscn) has a compiled world X/Z origin of (267.5, −203.5). | Trace the two main tracks, `qaed_ibrahim_loop`, the three switch markers, both platform placements and `xing_qaed_ibrahim_plaza`. Compare the mosque footprint, minaret, entrances, roof, palm arrangement, paving, street edges and Corniche sightlines against the photos. |
| Azarita | [Segment 02](../scenes/world/segments/seg_02_qaed_ibrahim_to_azarita.tscn) spans 410–710 m. [Shelter scene](../scenes/world/landmarks/azarita_station_shelter.tscn) has a compiled world X/Z origin of (491.2, −281.2). | Check both platforms, the shelter, `xing_champollion`, the adjoining blocks, pedestrian crossings, shopfronts and overhead wires. Inspect the approach in both directions. |

**Verify the platform locations early.** The compiled Azarita Bahri platform is near (349.4, −215.1), close to the segment boundary. The Qibly platform is near (492.5, −278.8), close to the shelter. They are about 157 m apart in plan. Check whether the stops are staggered in the references before moving either one. Qaed Ibrahim also has separate platform locations. Map coordinates are starting points, not surveyed measurements.

### Reference priorities

1. Compare [the mosque](references/leader_ibrahim_mosque.jpg) with [its aerial view](references/Leader_Ibrahim_Aerial.jpg) for proportions and orientation. Check the clock faces, balconies and roof silhouette independently of Raml’s tower.
2. Trace the approach and loop using [the incoming view](references/towards_qaed_ibrahim_station_above.jpg), [day aerial](references/qaed_ibrahim_station_aerial_footage.jpg) and [night aerial](references/qaed_ibrahim_station_aerial_footage_night.jpg). Check [the waterfront reference](references/conrich_sea_blocks.jpg) for the sea edge.
3. No photo explicitly named for Azarita was found in [the reference folder](references/). Inspect the wider views and identify what they actually show. Request local photos if the shelter or intersection remains ambiguous. [Existing screenshots](../assets/map_data/qa/screenshots/) are game renders for comparison, not photographs or proof of accuracy.
4. Consult the [visual brief](../assets/map_data/blueprints/visual_reference_brief.json), [landmarks](../assets/map_data/blueprints/landmarks.json), [route manifest](../assets/map_data/blueprints/route_manifest.json) and [tram standards](../assets/map_data/blueprints/tram_standards.json). Treat dimensions and feature counts as hypotheses. The visual brief still describes four Raml terminal tracks, superseded by the user's explicit three-track correction.

## Editing and integration

- The existing [Blender generator](../tools/blender/build_landmarks.py) has `build_el_qaed_ibrahim_mosque()` and `build_azarita_station_shelter()`. Their Godot landmark scenes reference GLBs. Inspect the node hierarchy and colliders before deciding what can be reused.
- Review [the generation workflow](MAP_GENERATION_E2E_WORKFLOW.md), [compiled geometry and placements](../assets/map_data/compiled/), [landmark builder](../scripts/world/gen/landmark_builder.gd) and [segment builder](../scripts/world/gen/build_segment.gd). Segment 01 also generates a park island and shrubs. Check for duplicate ground, vegetation, props, wires and collisions if replacing an area.
- Consider separate authored scenes like [Raml](../scenes/world/raml/precinct.tscn) for the next precincts. [The mount code](../scripts/world/raml/precinct_mount.gd) shows how to exclude overlapping generated content while retaining simulation markers. Calculate each area's own transform and footprint. Raml's 39.5° rotation and local coordinates are site-specific.
- Raml uses editable Curve3D paths and [live rail meshes](../scripts/world/raml/rail_path.gd). The eastern segments still use [baked meshes](../scripts/world/gen/mesh_builders.gd) and separate logical paths. Check both when changing an alignment. Keep edge IDs, station IDs, switch targets, officers, spawns and world-space seams intact. The compiled Y value of 4.20 m becomes 4.17 m for embedded track paths in the current builder.
- Keep close detail on landmarks and passenger areas, medium detail on surrounding façades, and editable materials with surface roughness. This was the agreed Raml standard. Confirm the eastern boundaries and any additional requirements before treating them as settled. Avoid changes to shared lighting or generators without checking all three segments.

## Raml decisions to preserve

The [editing guide](RAML_EDITING.md) links the six source scenes, Blender libraries and publishing instructions. [Review the latest Godot renders](../assets/map_data/qa/raml_views/), especially [the roof](../assets/map_data/qa/raml_views/roof.jpg), [terminals](../assets/map_data/qa/raml_views/terminal.jpg) and [curved mural](../assets/map_data/qa/raml_views/mural.jpg). Later user corrections supersede older planning notes.

- The canopy has an 8.5 m radius semicircular head. It projects 1.1 m past the pavilion center and about 0.74 m beyond the front corners. The roof and lower Mosaic parapet share the same 4.8 m elevation. The clear plaza spans 24 m from canopy edge to building frame.
- The hexagonal brick pavilion has three shuttered shop doors, three rear windows and two blank parallel walls. The tower has exactly two opposing clocks. Preserve the double-sided reddish marble seats, terracotta pillars, separate lamps and signs. Shops face the plaza. The curved Safiya frontage carries the mural.
- Two terminals sit between the arms and a third beside Saad Zaghloul Street. The three approaches rise 85 mm and taper flush over the last 10 m before the first intersection at local X = 86 m. Both through tracks and downstream rails stay embedded in asphalt. Gauge is 1.435 m between inside faces. No fences between individual tracks. Use fences at street edges where needed and keep crossings clear.
- Reddish beige paving and yellow-and-black concrete curbs are separate. Sidewalks are roughly 1–2 m wide. Both sides of medians have painted curbs. The fence base beside Saad is about 0.5 m wide and 0.2 m high.
- Normal map regeneration preserves the authored scenes. Running the Raml seed with `--publish` or resetting the Blender libraries can discard manual edits. Track fittings and overhead spans still need manual realignment after curve changes.

## Verification and outstanding work

The last Raml checks passed all [four static gates](../assets/map_data/qa/qa_report_static.json), 4,996 gauge samples and 110 fence-panel checks. The last roof check measured a 24.000 m plaza and 0.736 m front corner cover. These checks do not measure photographic likeness. Some geometry, signage and mural artwork are approximations.

**Performance remains open.** The latest Forward+ precinct review peaked at 1,033 draw calls. The separate project-wide live audit targets fewer than 260 draw calls and 950,000 primitives. The cameras and renderers differ. Capture a fresh baseline before comparing optimizations. The static pass does not establish live performance.

After eastern changes, rerun [static QA](../scripts/world/qa/run_qa_gates.gd), [the railway edit and reload test](../scripts/world/raml/rail_check.gd) and [the precinct review](../scripts/world/raml/review.gd) using the commands in the editing guide. Use [the live camera audit](../scripts/world/qa/render_qa_views.gd) for both eastern areas. Compare day and evening renders against the actual photos. Verify that a manual change to a single component survives a map rebuild and that the adjacent segment joins remain smooth.

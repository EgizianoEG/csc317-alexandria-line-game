# Editing the Raml precinct

Open [precinct.tscn](../scenes/world/raml/precinct.tscn) to see the whole site. Open a child scene to save changes to its parts. In a Godot Inspector, use **Make Unique** on a shared material before changing a single object's finish. The same rule applies to shared primitive mesh resources. Local units are metres. Positive X follows the rails east, positive Z points toward Saad Zaghloul Street, and Y zero is the asphalt surface.

| Scene | Contents |
| --- | --- |
| [station.tscn](../scenes/world/raml/station.tscn) | Head, arms, pillars, clocks, pavilion, roll-up doors, three rear windows, benches and soffit lighting |
| [urban.tscn](../scenes/world/raml/urban.tscn) | Mosaic building, curved Safiya wall, shops and surrounding façades |
| [street.tscn](../scenes/world/raml/street.tscn) | Platforms, plaza, roads, curbs, fence panels, pedestrian markings, lamps, poles, wires and signs |
| [rail.tscn](../scenes/world/raml/rail.tscn) | Seven Path3D edges, individual rail surfaces, sleepers, stops and junction fittings |
| [cecil.tscn](../scenes/world/raml/cecil.tscn) | Hotel arcade, windows, balconies and rooftop features |

The canopy head is a semicircle of radius 8.5 m centered at X = −5, Z = 2. Its front edge at X = −13.5 extends 1.1 m past the center of the pavilion front. The separate 4 m connector joins its diameter to the platform arms. The Mosaic portico at X = −37.5 leaves 24 m of plaza. The roof and lower parapet are at 4.8 m. The 4.7 m shop faces, 54 cm bow in the Safiya elevation, mural artwork, secondary shop names and hotel details are interpretations of the references.

## Railway

Select a Path3D and move its Curve3D points or tangent handles. The rail heads, grooves and bed regenerate in the editor. Sleepers and stops follow the path. Adjust the children under each Mount to offset individual pieces. Align modular junction fittings, platform edges, fences and wires separately after changing the route. Keep the seven edge IDs for the existing camera preview. Routing logic is unchanged.

The three terminal tracks rise 85 mm above road level and taper down over the final 10 m before the eastern street crossing at X = 86. The siding merges at X = 110. Both through tracks and the downstream tracks are embedded in asphalt. A millimetre-scale render offset prevents surface flicker. The editable fences are under Street/Boundaries on the street-facing edges only.

## Blender sources

- [Station parts](../assets/models/world/raml/station/source/station_parts.blend) and [rail fittings](../assets/models/world/raml/rail/source/raml_rail.blend) have an embedded Publish_selection.py. Select the relevant object and run the text in Blender to update the exported part. Godot reimports it on focus.
- [Safiya elevation](../assets/models/world/raml/urban/source/safiya.blend) uses a common origin. Export each modified object to its same-named OBJ one folder above source, with UVs, Y up, −Z forward and no materials.
- [Street railing](../assets/models/world/raml/street/source/fence.blend) contains the separate rods and rings of one panel. Export the panel as one mesh to fence.obj with the same axes.
- Edits to a shared Blender mesh affect every instance. Export a separate file and assign it in Godot for a unique variation.

## Rebuilding and checking

The normal segment build mounts the saved precinct scenes. It does not write them. The old single-object station GLB is no longer mounted. Runtime batching is optional on the precinct root. It leaves the editor nodes separate.

Run these commands at the project root with the Godot 4.8 executable on your path.

```powershell
godot --headless --path . --script res://scripts/world/gen/build_segment.gd -- --segment seg_00_raml_terminus
godot --headless --path . --script res://scripts/world/raml/rail_check.gd
godot --headless --path . --script res://scripts/world/raml/review.gd
godot --headless --path . --script res://scripts/world/qa/run_qa_gates.gd
godot --path . --windowed --resolution 1440x900 --script res://scripts/world/raml/review.gd
```

Rendered views go to `.godot/raml_views`. For comparison with the original seed, run `python -B tools/raml/seed.py street rail urban station cecil precinct`. It writes review copies in `.godot/raml_review`. The optional `--publish` flag replaces the named editor scenes and discards manual changes in them. Blender generator scripts likewise reset the corresponding source library.


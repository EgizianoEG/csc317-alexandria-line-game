# Alexandria Line

Drive a three-car blue tram from Mahatet El Raml through Qaed Ibrahim to Azarita in Alexandria, Egypt. Choose a departure rail, line up the switches, stop accurately and board passengers. After a win, keep driving without a timetable.

![Raml departure menu showing the three trams](docs/tram_preview/rail_selection.jpg)

## First trip

1. Open [project.godot](project.godot) in **Godot 4.8 Standard** and wait for the first import. The playable world is included. Blender, Python and map generation are optional for playing.
2. Press **F5**. Select **Rail 1 · Tram 174**, then **Start driving**. Leave Q and E untouched for the direct Bahri service.
3. Press **O**, wait for the boarding message, then press **O** again. Hold **W** once the doors close. Use **S** to brake.
4. Aim for **0 m** on the station display and stop fully. Board at Qaed Ibrahim before continuing to Azarita. Aim for at least **140 points**.
5. Choose **Keep driving** after winning. At the end of the line, close the doors and press **R** while stopped to drive from the other cab.

## Alpha scope compared with the proposal

The [original CSC317 proposal](docs/Alexandria%20Line%20Project%20Proposal-1.pdf) focused on driving a tram to a timetable through Alexandria. The alpha keeps that core experience, including cab mouse look, chase and orbit views, day-to-night lighting, station stops and scoring.

### Reduced or omitted for the demo

We narrowed the scope to simplify the initial alpha demo and submit it on time. In addition to the deadline constraint, performance and hardware resource limitations led us to lower visual detail and merge environment objects into a single uneditable mesh once their final look was accepted.

| Proposed feature | What the alpha includes |
| --- | --- |
| 3–5 km with 4–5 stations and 100–200 m of city on each side | Three stops from Raml to Azarita. The direct Bahri track spans about 713 m, with 624 m between the first and last station centers. Scenery coverage varies along the route. |
| Scores for punctuality, stopping accuracy and passenger comfort | Timeliness and stopping accuracy earn points at Qaed Ibrahim and Azarita. Boarding earns a bonus, including at Raml. Passenger comfort is unscored. |
| Moving traffic, pedestrians and changing signals | Parked vehicles and crossing officers with changing road-traffic directives. The demo omits moving road traffic, walking pedestrians and animated tram signals. |
| Cab lights, headlights and station lamps | Headlights and station lighting remain. Dedicated interior cab lighting was omitted. |
| Tram, bell, door and ambient sound effects | [Listen to the in-game demo](docs/tram_preview/sound_demo.wav) (18 seconds). The tram has a horn, bell, motor, rolling and brake sounds, junction clatter and folding-door effects. City ambience is still omitted. |

### Design and implementation changes

- **Doors and controls.** Each doorway uses four folding panels in place of the proposed sliding doors. Press **O** to operate the doors and **left-click** to sound the horn. The proposal assigned the mouse click to doors and a key to the horn.
- **World and vehicles.** A custom Python pipeline processes OpenStreetMap data alongside hand-edited Godot scenes. The proposal suggested a Godot map importer and a textured Blender tram. The alpha loads editable Godot car scenes with colored materials and transparent glass. Blender remains part of the environment workflow.
- **Renderer.** The project defaults to Godot 4.8 Forward Plus. Compatibility, the tentative choice in the proposal, remains available for testing.

The alpha also adds three selectable Raml departures, driver-controlled junctions, reversible cabs and free driving after a win.

## Guides

- [Editing the tram and UI, including procedural mode](docs/DEVELOPMENT.md#editing-the-train-and-screens)
- [Driving, controls, routes and scoring](docs/DRIVING.md)
- [Development, verification and troubleshooting](docs/DEVELOPMENT.md)
- [Raml editing](docs/RAML_EDITING.md) and [Qaed Ibrahim and Azarita editing](docs/EAST_EDITING.md)
- [Map generation workflow](docs/MAP_GENERATION_E2E_WORKFLOW.md) and [asset credits](docs/CREDITS.md)

## Project and contributors

CSC317 Computer Graphics & Visualization

- **Toqa Mohsen** (320210197) authored the driving, door, game rule, HUD and horn foundation in commit `d95e6ca`.
- **Abdulrahman Salem** (320240133) developed the world, integrated the tram systems and extended the playable route.

The current prototype covers three stops. Passenger spaces are intentionally empty. The car scenes are generated from procedural defaults, and derailments are represented by a stopped tram and a result screen.

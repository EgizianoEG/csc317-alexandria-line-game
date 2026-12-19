# Alexandria Line

Drive a three-car blue tram from Mahatet El Raml through Qaed Ibrahim to Azarita in Alexandria, Egypt. Choose a departure rail, line up the switches, stop accurately and board passengers. After a win, keep driving without a timetable.

![Raml departure menu showing the three trams](docs/tram_preview/rail_selection.jpg)

## First trip

1. Open [project.godot](project.godot) in **Godot 4.8 Standard** and wait for the first import. The playable world is included. Blender, Python and map generation are optional for playing.
2. Press **F5**. Select **Rail 1 · Tram 174**, then **Start driving**. Leave Q and E untouched for the direct Bahri service.
3. Press **O**, wait for the boarding message, then press **O** again. Hold **W** once the doors close. Use **S** to brake.
4. Aim for **0 m** on the station display and stop fully. Board at Qaed Ibrahim before continuing to Azarita. Aim for at least **140 points**.
5. Choose **Keep driving** after winning. At the end of the line, close the doors and press **R** while stopped to drive from the other cab.

## Guides

- [Driving, controls, routes and scoring](docs/DRIVING.md)
- [Development, verification and troubleshooting](docs/DEVELOPMENT.md)
- [Raml editing](docs/RAML_EDITING.md) and [Qaed Ibrahim and Azarita editing](docs/EAST_EDITING.md)
- [Map generation workflow](docs/MAP_GENERATION_E2E_WORKFLOW.md) and [asset credits](docs/CREDITS.md)

## Project and contributors

CSC317 Computer Graphics & Visualization · [Original proposal](docs/Alexandria%20Line%20Project%20Proposal-1.pdf)

- **Toqa Mohsen** (320210197) authored the driving, door, game rule, HUD and horn foundation in commit `d95e6ca`.
- **Abdulrahman Salem** (320240133) developed the world, integrated the tram systems and extended the playable route.

The current prototype covers three stops. Passenger spaces are intentionally empty. The cab and vehicle meshes are procedural, and derailments are represented by a stopped tram and a result screen.

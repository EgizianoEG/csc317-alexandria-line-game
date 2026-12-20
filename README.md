# Alexandria Line • Minimal demo

This branch is a short, untimed classroom demonstration. The full simulator, its report and its historical engineering notes refer to [main](https://github.com/EgizianoEG/csc317-alexandria-line-game/tree/main). Use this page for the demo discussion.

## Run and win

Open project.godot with Godot 4.8 Standard and press F5. When cloning, use Git LFS for the models, textures and skies. The exported Windows x64 executable also runs on its own.

1. Click Start driving. At Raml, press O to board instantly and O again to close. Traction resumes once they close.
2. Hold W to drive. Brake with S or stop with Space when the HUD says to board. Repeat the door sequence at Qaed Ibrahim.
3. Before the single Azarita switch, leave the default straight route to Bahri or press E for Qibly on the Dental College side. Q restores straight before reaching the points. The choice locks as the front reaches the switch.
4. Stop and open at Azarita to win. Passing a required stop without boarding loses. Play again returns to the menu.

Use mouse look in the cab, Home to centre, 1 for cab, 2 for chase, C to alternate, Escape to release or recapture the mouse and B for the bell and left click for the horn. The HUD reports speed and measured FPS. The project caps rendering at 40 FPS.

## Code discussion

| File | What to explain |
| --- | --- |
| scripts/main.gd | Connects input, saved scenes, door signals, station detectors and result screens. The middle car carries the detector, so the driver’s target is one car spacing ahead. |
| scripts/tram/tram_driver.gd | Speed changes by acceleration times elapsed seconds. Each car samples two bogie positions on a single route. Their midpoint and horizontal heading place the body. The bogies turn only with the car. |
| scripts/procedural/crossover_mesh.gd | Samples the same smooth transition between parallel curves as the driver. Only the section from 28 m to 64 m into the eastern segment switches tracks. |
| scripts/tram/doors.gd | Blocks opening in motion, toggles panel visibility and disables traction until closure. |
| scripts/ui/game_rules.gd | Counts three ordered boardings once each. No time pressure, accuracy bonuses or free drive. |
| scripts/world/environment_rig.gd | Daylight, shadows and sky. Facades use textured materials with diffuse and specular responses. The sea uses a plain material. |
| scripts/tram/tram_audio.gd | Speed changes recorded motor and rolling sounds. Door signals trigger individual samples. |

The editable cars and UI live under scenes/tram and scenes/ui. The game loads the compact map under scenes/world/preview. Offline generators and tests live under tools. The MVP keeps the detailed city while removing the other route choices, parked trains, reversing, orbit camera, projection switching, time transitions and advanced sound placement from play.

Run tools/verify.ps1 -Godot <path-to-Godot> -Suite All in PowerShell. The demo test exercises both destinations, camera selection, the door lock, station order and a missed departure.

# Alexandria Line: A Tram Driving Game

**Course:** CSC317 Computer Graphics & Visualization — Project Proposal & Repository  
**Team:**
- Toqa Mohsen (`320210197`)
- Abdulrahman Salem (`320240133`)

**Proposal Document:** [`docs/Alexandria Line Project Proposal-1.pdf`](docs/Alexandria%20Line%20Project%20Proposal-1.pdf)

---

## 1. Game Description

**Alexandria Line** is a 3D tram driving game set in Alexandria, Egypt. The player is the driver of a city tram and must run a timetable along a stretch of the real route—accelerating smoothly, braking in time, opening the doors at each station, and stopping accurately at the platform.

The route and surroundings are generated from real **OpenStreetMap** data, so the streets, buildings, and seafront follow the actual city. The game is a calm, skill-based driving challenge, scored on **punctuality**, **stopping accuracy**, and **passenger comfort**.

Rather than building the entire network, the playable scope focuses on a **3 to 5 km** segment with **4 or 5 stations**.

---

## 2. Proposed Features

| Course Requirement | How the Game Covers It |
| :--- | :--- |
| **3D World** | A strip of the city 100 to 200 metres either side of the track, generated from OpenStreetMap, with hand-placed stations and landmarks |
| **Camera** | Driver's cab view with mouse look, plus a chase camera and an orbit view toggle |
| **Lighting** | Directional sun with a day-to-evening cycle, tram headlights and cab lights, and station lamps at night |
| **Textures and Materials** | Textured tram body, rails, platforms, and building facades, plus glass with a transparent material |
| **User Interaction** | Keyboard throttle and brake, mouse look, click to open doors, and key presses for horn and camera switching |
| **Animation** | Moving tram along a curve, sliding doors, changing signals, and moving traffic and pedestrians |
| **Game Mechanics** | Run a timetable, stop accurately at every station, and finish with a high score |

---

## 3. Tools and Technologies

- **Game Engine:** Godot 4.x with the **Compatibility (OpenGL)** renderer (subject to change)
- **Language:** GDScript, plus Godot's shader language for small visual effects
- **Map Data:** OpenStreetMap, imported with an existing Godot importer (such as `3D-OSM-GODOT` or `Osmundi`) and cleaned up by hand (building heights and track alignment corrected manually)
- **Version Control:** Git and GitHub
- **3D & Texture Assets:** Primitive meshes, free CC0 low-poly models (Kenney, Quaternius), free textures, and Blender for the tram model and small edits *(all third-party assets will be credited in the final report)*
- **Audio:** Free sound effects for the tram, bell, doors, and city ambience

---

## 4. Project Structure

```text
csc317-alexandria-line-game/
├── project.godot          # Godot 4 project configuration (GL Compatibility)
├── icon.svg               # Project icon
├── README.md              # Project overview and documentation
├── docs/                  # Proposal and course documentation
├── addons/                # Godot plugins (e.g., OSM importers)
├── assets/
│   ├── audio/             # Tram, bell, door, and ambience SFX
│   ├── map_data/          # OpenStreetMap (.osm) exports and city data
│   ├── models/            # 3D models (tram, stations, buildings, props)
│   └── textures/          # Materials and surface textures
├── scenes/
│   ├── main.tscn          # Root entry scene
│   ├── tram/              # Tram, cab, and door scenes
│   ├── ui/                # HUD, timetable, and scoring UI
│   └── world/             # Track, stations, lighting, and city strip
├── scripts/
│   ├── main.gd            # Main scene controller
│   ├── tram/              # Throttle, braking, curve movement, cameras
│   ├── ui/                # Timetable, score, and HUD logic
│   └── world/             # Day-evening cycle, signals, traffic/pedestrians
└── shaders/               # Custom Godot shaders for visual effects
```

---

## 5. Getting Started

1. Install **Godot 4.x** (Standard GDScript version).
2. Clone this repository:
   ```bash
   git clone <repository-url>
   cd csc317-alexandria-line-game
   ```
3. Open **Godot 4**, click **Import**, and select `project.godot` in the repository root.
4. Run the project (`F5`) to launch `res://scenes/main.tscn`.

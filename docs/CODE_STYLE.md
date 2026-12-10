# Code Style & Team Conventions

This project follows the official [Godot GDScript Style Guide](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_styleguide.html) with a few team rules to keep Git merges clean.

---

## 1. Naming Conventions

| Element | Convention | Example |
| :--- | :--- | :--- |
| Folders & files | `snake_case` | `tram_controller.gd`, `cab_camera.tscn` |
| Classes (`class_name`) | `PascalCase` | `class_name TramController` |
| Scene Nodes | `PascalCase` | `CabCamera`, `DoorLeft`, `StationMarker` |
| Functions & variables | `snake_case` | `current_speed`, `open_doors()` |
| Private functions/vars | `_leading_underscore` | `_apply_braking(delta)` |
| Signals | `snake_case` (past tense) | `signal doors_opened`, `signal station_reached(station_id)` |
| Constants & Enums | `SCREAMING_SNAKE_CASE` | `const MAX_SPEED_MPS := 16.6` |
| Enum members | `SCREAMING_SNAKE_CASE` | `enum DoorState { CLOSED, OPENING, OPEN, CLOSING }` |

---

## 2. Formatting & Typing

- **Indentation:** Use **tabs** (enforced by `.editorconfig`).
- **Static typing:** Always type variables, parameters, and return values in Godot 4:

  ```gdscript
  const MAX_SPEED: float = 15.0

  @export var acceleration: float = 1.8
  @onready var _camera: Camera3D = $CabCamera

  var current_speed: float = 0.0

  func set_throttle(value: float, delta: float) -> void:
   current_speed = clampf(current_speed + value * acceleration * delta, 0.0, MAX_SPEED)
  ```

- **Script section order:**
  1. `class_name` / `extends`
  2. Docstring (`## ...`)
  3. `signal` declarations
  4. `enum` & `const`
  5. `@export` variables
  6. Public variables
  7. Private (`_`) variables & `@onready` references
  8. Built-in virtual methods (`_ready`, `_process`, `_physics_process`, `_input`)
  9. Public methods
  10. Private (`_`) methods & signal callbacks (`_on_<node>_<signal>`)

- **Docstrings & Comments:**
  - Use `##` above classes, exported properties, and public methods so Godot shows them in the Inspector and documentation viewer.
  - Comment *why* something is done (e.g., coordinate offsets for OSM data), not *what* the line literally does.

---

## 3. Scene & Signal Architecture

- **Call down, signal up:**
  - Parent nodes call methods on child nodes.
  - Child nodes emit signals upward—avoid fragile node paths like `get_node("../../../HUD")`.
- **Small, reusable scenes:** Keep the tram, cab, stations, signals, and HUD in separate `.tscn` files rather than building everything inside `main.tscn`.
- **Shaders:** Place custom shaders in `shaders/` with `.gdshader` extension using `snake_case` filenames (e.g., `water_seafront.gdshader`).

---

## 4. Git & Merge-Conflict Prevention

- **One editor per `.tscn` / `.tres` at a time:** Godot scene files are text-serialized and painful to merge if two people edit the same scene simultaneously. Coordinate before editing `main.tscn` or shared scenes.
- **Never commit `.godot/`:** Already ignored in `.gitignore`.
- **Commit messages:** Keep them short and clear (e.g., `feat(tram): add throttle and braking physics`, `fix(osm): align station 2 platform height`).

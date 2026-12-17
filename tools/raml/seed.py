"""Seed initial Godot scenes for Raml. Normal map generation never calls this script.

By default this writes review copies under .godot, so changes in the editor are safe.
Use --publish only when intentionally replacing the named scenes.
"""
import argparse
import importlib
from pathlib import Path
from scene import Scene

PARTS = ("street", "rail", "urban", "station")


def precinct(s):
    s.nodes["."] += 'script = ' + s.ext("Script", "res://scripts/world/raml/precinct.gd") + '\n'
    for part in PARTS:
        s.instance(part.title(), "res://scenes/world/raml/"+part+".tscn")
    s.instance("CecilHotelArcade","res://scenes/world/raml/cecil.tscn",
               (-84,.18,-53.8))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("parts", nargs="+", choices=(*PARTS,"precinct","cecil"))
    parser.add_argument("--publish",action="store_true")
    args = parser.parse_args()
    dest = Path("scenes/world/raml" if args.publish else ".godot/raml_review")
    dest.mkdir(parents=True,exist_ok=True)
    for part in args.parts:
        scene = Scene(part.title())
        if part=="precinct":
            precinct(scene)
        else:
            importlib.import_module(part).build(scene)
        scene.save(dest/(part+".tscn"))


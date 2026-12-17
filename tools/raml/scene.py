"""Small, deterministic Godot text-scene writer for seeding the Raml editor scenes."""
import json
import math
from pathlib import Path


def vec(xyz):
    return "Vector3(" + ", ".join(f"{n:.8g}" for n in xyz) + ")"


def fields(props):
    return "".join(f"{k} = {v}\n" for k, v in props.items())


class Scene:
    def __init__(self, name):
        self.external = {}
        self.resources = {}
        self.nodes = {".": f'[node name="{name}" type="Node3D"]\n'}
        self.materials = {}

    def ext(self, kind, source):
        key = (kind, source)
        idx = self.external.setdefault(key, len(self.external) + 1)
        return f'ExtResource("{idx}")'

    def sub(self, kind, props):
        # Curves are independent even when they initially have identical geometry.
        key = (kind, fields(props), len(self.resources) if kind == "Curve3D" else 0)
        idx = self.resources.setdefault(key, len(self.resources) + 1)
        return f'SubResource("{kind}_{idx}")'

    def mat(self, name, hexcolor, rough=.8, metal=0, pbr=None, tile=2, emission=0, texture=None):
        h = hexcolor.lstrip("#")
        rgb = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
        color = "Color(" + ", ".join(f"{c:.5f}" for c in rgb) + ", 1)"
        props = dict(resource_name=json.dumps(name), albedo_color=color,
                     roughness=rough, metallic=metal)
        if pbr:
            folder = f"res://assets/textures/pbr/{pbr}/"
            for key, file in (("albedo", "albedo"), ("roughness", "rough"), ("normal", "normal_gl")):
                props[key+"_texture"] = self.ext("Texture2D", folder+file+".jpg")
            props.update(normal_enabled="true", normal_scale=.68,
                         uv1_triplanar="true", uv1_scale=vec([1/tile]*3), texture_filter=5)
        if texture:
            props["albedo_texture"] = self.ext("Texture2D", texture)
        if emission:
            props.update(emission_enabled="true", emission=color, emission_energy_multiplier=emission)
        result = self.sub("StandardMaterial3D", props)
        self.materials[name] = result
        return result

    def node(self, path, kind, props, pos=(0,0,0), rot=(0,0,0), groups=(), instance=None):
        if path in self.nodes:
            raise ValueError(f"Duplicate node {path}")
        parent, _, name = path.rpartition("/")
        if parent and parent not in self.nodes:
            self.group(parent)
        attr = f'type="{kind}"' if not instance else f'instance={instance}'
        if groups:
            attr += f" groups={json.dumps(groups)}"
        transform = {}
        if any(pos):
            transform["position"] = vec(pos)
        if any(rot):
            transform["rotation"] = vec(map(math.radians, rot))
        self.nodes[path] = (f'[node name="{name}" parent="{parent or "."}" {attr}]\n'
                            + fields(transform) + fields(props))
        return path

    def group(self, path, pos=(0,0,0), rot=(0,0,0)):
        return self.node(path, "Node3D", {}, pos, rot)

    def instance(self, path, source, pos=(0,0,0), rot=(0,0,0), scale=(1,1,1)):
        props = {} if tuple(scale) == (1,1,1) else {"scale":vec(scale)}
        return self.node(path, None, props, pos, rot, instance=self.ext("PackedScene", source))

    def mesh(self, path, pos, rot, mesh, mat):
        props = {"material_override": self.materials.get(mat, mat), "mesh": mesh}
        if path.startswith(("Contact/","Markings/","Crossings/","Curbs/","Boundaries/",
                            "Platforms/Coping","Forecourt/Inlay","Safiya/","Power/")):
            props["cast_shadow"] = 0
        if path.startswith(("Contact/","Power/")):
            props["visibility_range_end"] = 155
        return self.node(path, "MeshInstance3D", props, pos, rot)

    def box(self, path, pos, size, mat, rot=(0,0,0), collision=False):
        self.mesh(path, pos, rot, self.sub("BoxMesh", {"size":vec(size)}), mat)
        if collision:
            self.node(path+"/Body", "StaticBody3D", {"collision_layer":25, "collision_mask":0})
            self.node(path+"/Body/Shape", "CollisionShape3D",
                      {"shape":self.sub("BoxShape3D", {"size":vec(size)})})
        return path

    def cyl(self, path, pos, radius, height, mat, rot=(0,0,0), top=None, segments=20):
        mesh = self.sub("CylinderMesh", dict(bottom_radius=radius, height=height,
                        top_radius=radius if top is None else top, radial_segments=segments, rings=1))
        return self.mesh(path, pos, rot, mesh, mat)

    def beam(self, path, a, b, radius, mat):
        x,y,z = (v-u for u,v in zip(a,b))
        length = math.dist(a,b)
        rot = (math.degrees(math.acos(y/length)), math.degrees(math.atan2(x,z)), 0)
        return self.cyl(path, tuple((u+v)/2 for u,v in zip(a,b)), radius, length, mat, rot, segments=8)

    def save(self, path):
        parts = ["[gd_scene format=3]\n"]
        for (kind, source), idx in self.external.items():
            parts.append(f'[ext_resource type="{kind}" path="{source}" id="{idx}"]\n')
        for (kind, props, _), idx in self.resources.items():
            parts.append(f'[sub_resource type="{kind}" id="{kind}_{idx}"]\n'+props)
        Path(path).write_text("\n".join(parts + list(self.nodes.values())), encoding="utf-8")
        print(path, len(self.nodes), "nodes")

    def quad(self, path, pos, sizeXY, mat, rot=(0,0,0)):
        mesh = self.sub("QuadMesh", {"size":f"Vector2({sizeXY[0]}, {sizeXY[1]})"})
        return self.mesh(path, pos, rot, mesh, mat)

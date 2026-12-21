#!/usr/bin/env python3
"""Prepare the VRoid anime characters (CC0 / VRoid Hub free licence, see CREDITS.md) for Godot's built-in glTF
importer, with no editor plugin:

  * a .vrm is a binary glTF. VRM 0.x models face -Z, so each one gets a parent node turned 180 degrees, which
    Godot's importer bakes into the skeleton rest (rest_fixer/apply_node_transforms).
  * a BoneMap from the file's own VRM humanoid table to Godot's SkeletonProfileHumanoid, plus the same import
    retarget settings on the Quaternius animation library. Both skeletons end up with the same bone names and
    normalised rests, so every library clip plays on every anime character.

Usage: python3 tools/prep_vrm.py      (reads godot/assets/vendor/vroid/*.vrm, writes godot/assets/generated/vrm/)
"""
import json, re, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "godot"
SRC = ROOT / "assets/vendor/vroid"
OUT = ROOT / "assets/generated/vrm"
UAL = ROOT / "assets/vendor/quaternius_universal_animation_library/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"

SIDES = {"Shoulder", "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot", "Toes", "Eye"}
FINGERS = {"Index": "Index", "Middle": "Middle", "Ring": "Ring", "Little": "Little"}
UAL_MAP = {"Root": "root", "Hips": "pelvis", "Spine": "spine_01", "Chest": "spine_02", "UpperChest": "spine_03",
           "Neck": "neck_01", "Head": "Head"}
for s, q in (("Left", "l"), ("Right", "r")):
    UAL_MAP.update({f"{s}Shoulder": f"clavicle_{q}", f"{s}UpperArm": f"upperarm_{q}", f"{s}LowerArm": f"lowerarm_{q}",
                    f"{s}Hand": f"hand_{q}", f"{s}UpperLeg": f"thigh_{q}", f"{s}LowerLeg": f"calf_{q}",
                    f"{s}Foot": f"foot_{q}", f"{s}Toes": f"ball_{q}",
                    f"{s}ThumbMetacarpal": f"thumb_01_{q}", f"{s}ThumbProximal": f"thumb_02_{q}", f"{s}ThumbDistal": f"thumb_03_{q}"})
    for f, u in (("Index", "index"), ("Middle", "middle"), ("Ring", "ring"), ("Little", "pinky")):
        UAL_MAP.update({f"{s}{f}Proximal": f"{u}_01_{q}", f"{s}{f}Intermediate": f"{u}_02_{q}", f"{s}{f}Distal": f"{u}_03_{q}"})


def profile_name(vrm0: str) -> str | None:
    """VRM 0.x humanoid bone name -> Godot SkeletonProfileHumanoid name."""
    n = vrm0[0].upper() + vrm0[1:]
    if n in ("Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "Jaw"): return n
    m = re.match(r"(Left|Right)(Thumb|Index|Middle|Ring|Little)(Proximal|Intermediate|Distal)$", n)
    if m:
        side, f, seg = m.groups()
        if f == "Thumb":   # VRM 0.x thumb Proximal/Intermediate/Distal = Godot Metacarpal/Proximal/Distal
            seg = {"Proximal": "Metacarpal", "Intermediate": "Proximal", "Distal": "Distal"}[seg]
        return side + f + seg
    m = re.match(r"(Left|Right)(\w+)$", n)
    return n if m and m.group(2) in SIDES else None


def bonemap_tres(path: Path, mapping: dict) -> None:
    lines = ['[gd_resource type="BoneMap" load_steps=2 format=3]', "",
             '[sub_resource type="SkeletonProfileHumanoid" id="1"]', "", "[resource]", 'profile = SubResource("1")']
    lines += [f'bone_map/{k} = &"{v}"' for k, v in sorted(mapping.items())]
    path.write_text("\n".join(lines) + "\n")


def retarget(skeleton_path: str, bonemap: str, extra: str = "") -> str:
    return ('_subresources={\n"nodes": {\n"PATH:%s": {\n"retarget/bone_map": Resource("%s"),\n'
            '"retarget/bone_renamer/rename_bones": true,\n"retarget/bone_renamer/unique_node/make_unique": true,\n'
            '"retarget/bone_renamer/unique_node/skeleton_name": "GeneralSkeleton",\n'
            '"retarget/rest_fixer/apply_node_transforms": true,\n"retarget/rest_fixer/normalize_position_tracks": true,\n'
            '"retarget/rest_fixer/overwrite_axis": true,\n"retarget/rest_fixer/fix_silhouette/enable": true,\n'
            '"retarget/rest_fixer/fix_silhouette/threshold": 15.0%s\n}\n}\n}\n') % (skeleton_path, bonemap, extra)


def import_file(path: Path, sub: str) -> None:
    path.write_text('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n'
                    'nodes/root_type=""\nnodes/apply_root_scale=true\nnodes/root_scale=1.0\n'
                    'meshes/ensure_tangents=true\nmeshes/generate_lods=true\nmeshes/create_shadow_meshes=true\n'
                    'skins/use_named_skins=true\nanimation/import=true\nanimation/fps=30\n'
                    'animation/remove_immutable_tracks=true\n' + sub)


def flip(src: Path, dst: Path) -> dict:
    b = src.read_bytes()
    jlen = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jlen])
    rest = b[20 + jlen:]
    scene = j["scenes"][j.get("scene", 0)]
    j["nodes"].append({"name": "VRMFlip", "rotation": [0, 1, 0, 0], "children": scene["nodes"]})
    scene["nodes"] = [len(j["nodes"]) - 1]
    js = json.dumps(j, ensure_ascii=False, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + rest
    dst.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    return j


def sidecar(j: dict) -> dict:
    """What Godot's glTF importer drops from the VRM extension: spring-bone chains (hair, skirt, sleeves), face
    expressions (blend-shape indices on the face mesh) and each material's MToon shade colour."""
    vrm, nodes = j["extensions"]["VRM"], j["nodes"]
    children = {i: n.get("children", []) for i, n in enumerate(nodes)}
    chains = []
    for g in vrm["secondaryAnimation"]["boneGroups"]:
        if g.get("comment") == "Bust": continue
        for root in g["bones"]:
            end = root
            while children[end]: end = children[end][0]
            if end == root: continue
            chains.append({"root": nodes[root]["name"], "end": nodes[end]["name"], "stiffness": g["stiffiness"],
                           "drag": g["dragForce"], "gravity": g["gravityPower"], "radius": g["hitRadius"],
                           "group": g.get("comment", "")})
    face = {}
    for bg in vrm["blendShapeMaster"]["blendShapeGroups"]:
        key = (bg.get("presetName") or "unknown") if bg.get("presetName") != "unknown" else bg["name"].lower()
        if bg["binds"]: face[key] = [b["index"] for b in bg["binds"] if b["mesh"] == 0]
    shade = {}
    for m in vrm["materialProperties"]:
        v = m.get("vectorProperties", {})
        c, s = v.get("_Color", [1, 1, 1, 1]), v.get("_ShadeColor", [1, 1, 1, 1])
        shade[m["name"]] = [round(s[k] / max(c[k], 0.05), 3) for k in range(3)]
    return {"springs": chains, "face": face, "shade": shade}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for vrm in sorted(SRC.glob("*.vrm")):
        name = vrm.stem.replace(" ", "_")
        j = flip(vrm, OUT / f"{name}.glb")
        mapping = {}
        for hb in j["extensions"]["VRM"]["humanoid"]["humanBones"]:
            p = profile_name(hb["bone"])
            if p: mapping[p] = j["nodes"][hb["node"]]["name"]
        mapping["Root"] = "Root"
        bonemap_tres(OUT / f"{name}_bonemap.tres", mapping)
        import_file(OUT / f"{name}.glb.import", retarget("VRMFlip/Skeleton3D", f"res://assets/generated/vrm/{name}_bonemap.tres"))
        (OUT / f"{name}.json").write_text(json.dumps(sidecar(j), indent=1))
        print(f"  {name}: {len(mapping)} humanoid bones")
    bonemap_tres(OUT / "ual_bonemap.tres", UAL_MAP)
    imp = UAL.with_name(UAL.name + ".import")
    s = imp.read_text()
    s = re.sub(r"_subresources=\{(\}\n|\n.*?\n\}\n\}\n\}\n)", "", s, flags=re.S)   # the default {} or our earlier block
    s = s.rstrip("\n") + "\n" + retarget("Armature/Skeleton3D", "res://assets/generated/vrm/ual_bonemap.tres")
    imp.write_text(s)
    print("  animation library: retargeted to the humanoid profile")


if __name__ == "__main__":
    main()

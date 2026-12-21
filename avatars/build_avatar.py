"""Build one Guild avatar with MPFB2 in Blender and render a preview.

Usage: blender --background --python avatars/build_avatar.py -- <spec.json> <out_dir>
Spec keys: name, phenotype, targets{name: value}, skin, hair, eyebrows, eyelashes, eyes, clothes[],
           colors{hair, clothes:{asset: rgb}, eyes}, extras[] (see extras.py).
"""
import bpy, json, math, os, sys
from importlib import import_module
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import extras  # our own fantasy parts (horns, wings, tail, crown)

P = "bl_ext.user_default.mpfb"
HS = import_module(P + ".services.humanservice").HumanService

spec_path, out_dir = sys.argv[sys.argv.index("--") + 1:][:2]
spec = json.load(open(spec_path))
os.makedirs(out_dir, exist_ok=True)

# ---------------------------------------------------------------- clean scene
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

# ---------------------------------------------------------------- human
info = HS._create_default_human_info_dict()
info["phenotype"].update(spec["phenotype"])
info["targets"] = [{"target": k, "value": v} for k, v in spec.get("targets", {}).items()]
for part in ("eyes", "eyebrows", "eyelashes", "hair", "teeth", "tongue"):
    if spec.get(part):
        info[part] = spec[part]
info["clothes"] = spec.get("clothes", [])
info["skin_mhmat"] = spec["skin"]
info["skin_material_type"] = "GAMEENGINE"          # plain Principled BSDF + textures: exports cleanly to glTF/VRM
info["eyes_material_type"] = "MAKESKIN"
info["clothes_material_type"] = "MAKESKIN"
info["rig"] = "game_engine"
info["alternative_materials"] = {}
settings = HS.get_default_deserialization_settings()
settings["subdiv_levels"] = 0
basemesh = HS.deserialize_from_dict(info, settings)
rig = basemesh.parent if basemesh.parent and basemesh.parent.type == "ARMATURE" else next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
print("basemesh", basemesh.name, "rig", rig and rig.name, "objects", [o.name for o in bpy.data.objects])

# ---------------------------------------------------------------- recolour
def principled(mat):
    return next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if mat and mat.use_nodes else None

def tint(obj, rgb, strength=1.0):
    """Multiply the material's base-colour texture by rgb (keeps texture detail, shifts hue)."""
    for slot in obj.material_slots:
        m = slot.material
        if not m:
            continue
        m = m.copy(); slot.material = m
        bsdf = principled(m)
        if not bsdf:
            continue
        nt = m.node_tree
        src = bsdf.inputs["Base Color"].links[0].from_socket if bsdf.inputs["Base Color"].links else None
        mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = strength
        if src:
            # desaturate first so the tint, not the original colour, decides the hue
            bw = nt.nodes.new("ShaderNodeRGBToBW"); nt.links.new(src, bw.inputs[0])
            boost = nt.nodes.new("ShaderNodeMath"); boost.operation = "MULTIPLY"; boost.inputs[1].default_value = 1.6
            nt.links.new(bw.outputs[0], boost.inputs[0])
            nt.links.new(boost.outputs[0], mix.inputs["A"])
        else:
            mix.inputs["A"].default_value = (1, 1, 1, 1)
        mix.inputs["B"].default_value = (*rgb, 1)
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

def multiply(obj, rgb):
    """Multiply base colour by rgb without desaturating (skin tone shifts)."""
    for slot in obj.material_slots:
        bsdf = principled(slot.material)
        if not bsdf or not bsdf.inputs["Base Color"].links:
            continue
        nt = slot.material.node_tree
        src = bsdf.inputs["Base Color"].links[0].from_socket
        mix = nt.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        nt.links.new(src, mix.inputs["A"]); mix.inputs["B"].default_value = (*rgb, 1)
        nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

if spec.get("skin_tint"):
    multiply(basemesh, spec["skin_tint"])
EYES = os.path.join(os.path.dirname(import_module(P + ".services.locationservice").LocationService.get_user_data("eyes")), "eyes", "materials")
eyes_obj = next((o for o in bpy.data.objects if o.name.endswith(("high-poly", "low-poly"))), None)
if eyes_obj and spec.get("eye_color"):
    img = bpy.data.images.load(os.path.join(EYES, spec["eye_color"] + "_eye.png"))
    for n in eyes_obj.material_slots[0].material.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            n.image = img
    if spec.get("eye_tint"):
        multiply(eyes_obj, spec["eye_tint"])

colors = spec.get("colors", {})
for o in bpy.data.objects:
    if o.type != "MESH" or o == basemesh:
        continue
    low = o.name.lower()
    if colors.get("hair") and any(k in low for k in ("hair", "bob", "ponytail", "braid", "long", "short", "afro")) and "eyebrow" not in low:
        tint(o, colors["hair"])
    for key, rgb in colors.get("clothes", {}).items():
        if key.lower() in low:
            tint(o, rgb)

# ---------------------------------------------------------------- fantasy extras
for ex in spec.get("extras", []):
    extras.add(ex, basemesh, rig)

# ---------------------------------------------------------------- studio preview
scene = bpy.context.scene
for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
    try:
        scene.render.engine = eng; break
    except TypeError:
        pass
scene.render.resolution_x, scene.render.resolution_y = 900, 1200
scene.render.film_transparent = False
scene.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in bpy.types.ColorManagedViewSettings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
world = bpy.data.worlds.new("w"); scene.world = world; world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs[0].default_value = (0.05, 0.035, 0.03, 1); bg.inputs[1].default_value = 0.6

bbox = [basemesh.matrix_world @ Vector(c) for c in basemesh.bound_box]
height = max(v.z for v in bbox)
def light(name, kind, loc, energy, color, size=2.0):
    L = bpy.data.lights.new(name, kind); L.energy = energy; L.color = color
    if kind == "AREA": L.size = size
    o = bpy.data.objects.new(name, L); o.location = loc; scene.collection.objects.link(o)
    o.rotation_euler = (Vector((0, 0, height * 0.6)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
light("key", "AREA", (1.6, -2.2, height * 0.95), 450, (1.0, 0.86, 0.72), 1.5)
light("fill", "AREA", (-2.2, -1.6, height * 0.7), 160, (0.75, 0.82, 1.0), 2.5)
light("rim", "AREA", (0.4, 2.4, height * 1.1), 380, (1.0, 0.7, 0.45), 1.2)

cam_d = bpy.data.cameras.new("cam"); cam_d.lens = 85
cam = bpy.data.objects.new("cam", cam_d); scene.collection.objects.link(cam); scene.camera = cam

def shot(path, target_z, dist, side=0.25):
    cam.location = (dist * side, -dist, target_z + 0.03)
    cam.rotation_euler = (Vector((0, 0, target_z)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)

shot(os.path.join(out_dir, f"{spec['name']}_full.png"), height * 0.55, height * 2.9)
shot(os.path.join(out_dir, f"{spec['name']}_face.png"), height * 0.925, 1.15, 0.15)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, f"{spec['name']}.blend"))
print("DONE", spec["name"], "height", round(height, 3))

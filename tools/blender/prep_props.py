"""Make Poly Haven models game-ready: decimate, thin tree leaf cards, shrink textures, export GLB.
Usage: blender -b -P prep_props.py -- <src_models_dir> <out_dir> [names...]"""
import bpy, bmesh, sys, os, random, glob
argv = sys.argv[sys.argv.index('--') + 1:]
SRC, OUT = argv[0], argv[1]
only = set(argv[2:])
# name: (target_tris_for_solid_meshes, leaf_keep_fraction or None, texture_px, uniform_scale)
RULES = {
    'island_tree_01': (6000, 0.16, 2048, 1.7), 'island_tree_02': (6000, 0.18, 2048, 1.8),
    'tree_small_02': (5000, 0.14, 2048, 1.6), 'jacaranda_tree': (12000, 0.06, 2048, 0.75),
    'street_lamp_01': (4000, None, 1024, 1.6), 'street_lamp_02': (3000, None, 1024, 1.0),
    'fire_hydrant': (2500, None, 1024, 1.0), 'concrete_road_barrier': (1500, None, 1024, 1.0),
    'boulder_01': (2500, None, 1024, 1.0), 'modular_electricity_poles': (8000, None, 1024, 1.3),
    'metal_trash_can': (3000, None, 1024, 1.0), 'painted_wooden_bench': (2000, None, 1024, 1.0),
    'planter_box_01': (2000, None, 1024, 1.0), 'utility_box_01': (2000, None, 1024, 1.0),
    'water_manhole_cover': (800, None, 1024, 1.0), 'trashbag': (1500, None, 512, 1.0),
    'cardboard_box_01': (1000, None, 512, 1.0), 'Barrel_01': (1500, None, 1024, 1.0),
    'wooden_crate_01': (1500, None, 1024, 1.0), 'exterior_aircon_unit': (3000, None, 1024, 1.0),
    'service_pistol': (6000, None, 1024, 1.0), 'baseball_bat': (1200, None, 512, 1.0),
    'bolt_action_rifle_7_62': (8000, None, 1024, 1.0), 'security_light': (1500, None, 512, 1.0),
    'grass_medium_01': (3000, None, 1024, 3.0), 'fern_02': (3000, None, 1024, 1.2),
    'modular_fire_escape': (6000, None, 1024, 1.0), 'rollershutter_door': (1200, None, 1024, 1.0),
    'covered_car': (5000, None, 1024, 1.0), 'modular_chainlink_fence': (4000, None, 1024, 1.0),
    'WetFloorSign_01': (300, None, 512, 1.0), 'CashRegister_01': (3000, None, 1024, 1.0),
}
def tris(o): return sum(len(p.vertices) - 2 for p in o.data.polygons)

def thin_leaves(obj, mat_index, keep, grow):
    """Keep a random fraction of leaf-card islands; scale kept cards up so the canopy stays full."""
    bm = bmesh.new(); bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    leaf_faces = [f for f in bm.faces if f.material_index == mat_index]
    parent = {}
    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]; x = parent[x]
        return x
    for f in leaf_faces:
        vs = [v.index for v in f.verts]
        for v in vs: parent.setdefault(v, v)
        r0 = find(vs[0])
        for v in vs[1:]:
            r = find(v)
            if r != r0: parent[r] = r0
    islands = {}
    for f in leaf_faces: islands.setdefault(find(f.verts[0].index), []).append(f)
    rnd = random.Random(7)
    kill = []
    bm.verts.ensure_lookup_table()
    for faces in islands.values():
        if rnd.random() < keep:
            vs = {v for f in faces for v in f.verts}
            c = sum((v.co for v in vs), start=vs.__iter__().__next__().co * 0) / len(vs)
            for v in vs: v.co = c + (v.co - c) * grow
        else:
            kill.extend(faces)
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(obj.data); bm.free()
    return len(islands)

os.makedirs(OUT, exist_ok=True)
for name, (target, leaf_keep, px, scale) in RULES.items():
    if only and name not in only: continue
    path = os.path.join(SRC, name, name + '.gltf')
    if not os.path.exists(path): print('MISSING', name); continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    before = sum(tris(o) for o in meshes)
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        if leaf_keep:
            for i, slot in enumerate(o.material_slots):
                m = slot.material
                if m and (m.blend_method in ('BLEND', 'HASHED', 'CLIP')) and ('leaf' in m.name.lower() or 'leaves' in m.name.lower() or 'foliage' in m.name.lower()):
                    n = thin_leaves(o, i, leaf_keep, 2.3)
                    print('  leaves', m.name, 'islands', n)
        # Decimate whatever is still heavy (trunk, solid props).
        share = target * tris(o) / max(1, sum(tris(x) for x in meshes))
        if leaf_keep:
            # Only decimate non-leaf faces: split them off first.
            pass
        if tris(o) > share * 1.2 and not leaf_keep:
            mod = o.modifiers.new('dec', 'DECIMATE'); mod.ratio = max(0.01, share / tris(o)); mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier='dec')
    if leaf_keep:
        # Decimate trunk material faces separately.
        for o in meshes:
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
            bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='DESELECT')
            for i, slot in enumerate(o.material_slots):
                m = slot.material
                if m and not ('leaf' in m.name.lower() or 'leaves' in m.name.lower() or 'foliage' in m.name.lower()):
                    o.active_material_index = i; bpy.ops.object.material_slot_select()
            bpy.ops.mesh.separate(type='SELECTED'); bpy.ops.object.mode_set(mode='OBJECT')
        for o in [x for x in bpy.data.objects if x.type == 'MESH' and x not in meshes]:
            if tris(o) > target:
                bpy.context.view_layer.objects.active = o
                mod = o.modifiers.new('dec', 'DECIMATE'); mod.ratio = target / tris(o)
                bpy.ops.object.modifier_apply(modifier='dec')
    if leaf_keep:
        for o in meshes:
            if tris(o) > 26000:
                bpy.context.view_layer.objects.active = o
                mod = o.modifiers.new('dec', 'DECIMATE'); mod.ratio = 26000 / tris(o)
                bpy.ops.object.modifier_apply(modifier='dec')
    for img in bpy.data.images:
        if img.size[0] > px: img.scale(px, px * img.size[1] // max(1, img.size[0]))
    for o in bpy.data.objects:
        if o.parent is None: o.scale = [s * scale for s in o.scale]
    for m in bpy.data.materials:  # Godot handles alpha-scissor foliage far better than hashed/blend
        if m.blend_method in ('HASHED', 'BLEND') and any(k in m.name.lower() for k in ('leaf', 'leaves', 'foliage', 'grass', 'fern')):
            m.blend_method = 'CLIP'
    after = sum(tris(o) for o in bpy.data.objects if o.type == 'MESH')
    out = os.path.join(OUT, name + '.glb')
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='WEBP', export_image_quality=88, export_yup=True)
    print('PROP', name, before, '->', after, 'tris', round(os.path.getsize(out) / 1e6, 1), 'MB')

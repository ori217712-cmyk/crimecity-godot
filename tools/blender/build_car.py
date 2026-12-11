"""Procedural sedan: lofted body + subdivision, glass, wheel arches, lights, mirrors, interior, wheels.
Front is Blender -Y (Godot +Z). Usage: blender -b -P build_car.py -- <out_dir> [variant]"""
import bpy, bmesh, sys, os, math
from mathutils import Vector
argv = sys.argv[sys.argv.index('--') + 1:]
OUT = argv[0]; VARIANT = argv[1] if len(argv) > 1 else 'sedan'
bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, color, metal=0.0, rough=0.5, emit=None, alpha=1.0, coat=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    if coat: b.inputs['Coat Weight'].default_value = coat
    if emit:
        b.inputs['Emission Color'].default_value = (*emit, 1); b.inputs['Emission Strength'].default_value = 3.0
    if alpha < 1:
        b.inputs['Alpha'].default_value = alpha; m.blend_method = 'BLEND'
    return m
M = {
    'Paint': mat('Paint', (0.55, 0.05, 0.04), 0.6, 0.28, coat=1.0),
    'Glass': mat('Glass', (0.01, 0.015, 0.02), 0.3, 0.04, alpha=0.78),
    'Black': mat('Trim', (0.015, 0.015, 0.015), 0.0, 0.55),
    'Chrome': mat('Chrome', (0.8, 0.8, 0.82), 1.0, 0.12),
    'Head': mat('Headlight', (0.9, 0.9, 0.95), 0.2, 0.1, emit=(1.0, 0.95, 0.85)),
    'Tail': mat('Taillight', (0.5, 0.02, 0.02), 0.1, 0.2, emit=(1.0, 0.03, 0.02)),
    'Interior': mat('Interior', (0.06, 0.055, 0.05), 0.0, 0.8),
    'Tire': mat('Tire', (0.025, 0.025, 0.025), 0.0, 0.85),
    'Rim': mat('Rim', (0.6, 0.6, 0.62), 1.0, 0.25),
    'Plate': mat('Plate', (0.85, 0.85, 0.8), 0.0, 0.4),
    'LightRed': mat('LightRed', (0.6, 0.02, 0.02), 0.0, 0.2, emit=(1.0, 0.02, 0.02)),
    'LightBlue': mat('LightBlue', (0.02, 0.05, 0.6), 0.0, 0.2, emit=(0.05, 0.2, 1.0)),
}
POLICE = VARIANT == 'police'
if POLICE: VARIANT_SHAPE = 'sedan'

# Station table: y, bottom z, half width, belt z, top z (hood/trunk) or None, roof z, roof half width
L = 1.0
ST = [
    (-2.36, 0.30, 0.78, 0.62, 0.66, None, None),
    (-2.25, 0.24, 0.86, 0.70, 0.76, None, None),
    (-1.90, 0.22, 0.90, 0.76, 0.86, None, None),
    (-1.40, 0.22, 0.92, 0.80, 0.92, None, None),
    (-0.95, 0.22, 0.93, 0.86, 0.97, None, None),
    (-0.50, 0.22, 0.93, 0.90, None, 1.41, 0.66),
    (0.10, 0.22, 0.93, 0.91, None, 1.45, 0.68),
    (0.60, 0.22, 0.93, 0.92, None, 1.42, 0.66),
    (1.10, 0.22, 0.92, 0.94, 1.04, None, None),
    (1.55, 0.22, 0.91, 0.95, 1.06, None, None),
    (2.10, 0.25, 0.88, 0.92, 1.03, None, None),
    (2.36, 0.32, 0.80, 0.86, 0.92, None, None),
]
if VARIANT == 'suv':  # taller body, roof runs to the tail
    ST = [(y * 1.02, zb + 0.08, hw * 1.03, belt + 0.18, (top + 0.2) if top else None, (rz + 0.32) if rz else None, (rw + 0.04) if rw else None)
          for (y, zb, hw, belt, top, rz, rw) in ST]
    ST[8] = (ST[8][0], ST[8][1], ST[8][2], ST[8][3], None, 1.72, 0.68)  # SUV: roof runs to the back
    ST[9] = (ST[9][0], ST[9][1], ST[9][2], ST[9][3], None, 1.70, 0.68)
    ST[10] = (ST[10][0], ST[10][1], ST[10][2], ST[10][3], None, 1.62, 0.66)
COLS = 9
def section(y, zb, hw, belt, top, rz, rw):
    pts = [(0, zb), (hw * 0.9, zb), (hw, zb + 0.16), (hw, belt - 0.12), (hw * 0.975, belt)]
    if rz:
        pts += [(rw + 0.07, belt + 0.08), (rw + 0.02, rz - 0.04), (rw * 0.55, rz), (0, rz + 0.01)]
    else:
        pts += [(hw * 0.88, top - 0.01), (hw * 0.62, top + 0.01), (hw * 0.3, top + 0.02), (0, top + 0.02)]
    return [Vector((x, y, z)) for x, z in pts]

bm = bmesh.new()
crease = bm.edges.layers.float.new('crease_edge')
grid = []
for st in ST:
    sec = section(*st)
    full = [Vector((-p.x, p.y, p.z)) for p in reversed(sec[1:])] + sec  # [s8'..s1', s0, s1..s8]
    grid.append([bm.verts.new(p) for p in full])
n = len(grid[0])  # 17; index 0 and 16 are both the roof centre -> welded below
greenhouse = [st[5] is not None for st in ST]
def band(c):  # face between columns c and c+1 -> section band i (between sec i and i+1)
    return 7 - c if c < 8 else c - 8
for r in range(len(grid) - 1):
    for c in range(n - 1):
        f = bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
        i = band(c)
        g0, g1 = greenhouse[r], greenhouse[r + 1]
        f.material_index = 0
        if g0 and g1 and i in (4, 5): f.material_index = 1            # side windows
        if (g0 != g1) and i in (4, 5, 6, 7): f.material_index = 1     # windscreen / rear screen
# Front and rear caps
for idx, row in ((0, grid[0]), (1, grid[-1])):
    cv = bm.verts.new(sum((v.co for v in row), Vector()) / len(row))
    for i in range(len(row) - 1):
        bm.faces.new((row[i + 1], row[i], cv) if idx == 0 else (row[i], row[i + 1], cv))
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
# Creases: belt line, roof edges and hood shoulders keep the body crisp after subdivision.
def near(v, x, z): return abs(abs(v.co.x) - x) < 1e-3 and abs(v.co.z - z) < 1e-3
for r, st in enumerate(ST):
    sec = section(*st)
    for e in bm.edges:
        a, b = e.verts
        if abs(a.co.y - b.co.y) > 1e-3 or abs(a.co.y - st[0]) > 1e-3: continue
for e in bm.edges:
    a, b = e.verts
    if abs(a.co.y - b.co.y) < 1e-3: continue  # only longitudinal edges
    for (secidx, val) in ((4, 0.8), (6, 0.6), (5, 0.5), (1, 0.9)):
        ra = [r for r, st in enumerate(ST) if abs(st[0] - a.co.y) < 1e-3]
        rb = [r for r, st in enumerate(ST) if abs(st[0] - b.co.y) < 1e-3]
        if not ra or not rb: continue
        pa, pb = section(*ST[ra[0]])[secidx], section(*ST[rb[0]])[secidx]
        if near(a, pa.x, pa.z) and near(b, pb.x, pb.z) and a.co.x * b.co.x >= 0:
            e[crease] = val
# Crease the glass outline so windows keep sharp borders
for e in bm.edges:
    mats = {f.material_index for f in e.link_faces}
    if len(mats) == 2: e[crease] = 0.9
me = bpy.data.meshes.new('Body'); bm.to_mesh(me); bm.free()
body = bpy.data.objects.new('Body', me); bpy.context.collection.objects.link(body)
for k in ('Paint', 'Glass'): me.materials.append(M[k])
sub = body.modifiers.new('sub', 'SUBSURF'); sub.levels = 2; sub.render_levels = 2
bpy.context.view_layer.objects.active = body; body.select_set(True)
bpy.ops.object.modifier_apply(modifier='sub')
bpy.ops.object.shade_smooth()

# Wheel arches
axles = [(-1.42, 0.0), (1.40, 0.0)] if VARIANT != 'suv' else [(-1.48, 0.0), (1.45, 0.0)]
WR = 0.36 if VARIANT != 'suv' else 0.40
for ay, _ in axles:
    bpy.ops.mesh.primitive_cylinder_add(radius=WR + 0.06, depth=3.0, location=(0, ay, WR), rotation=(0, math.pi / 2, 0), vertices=48)
    cut = bpy.context.object
    mod = body.modifiers.new('arch', 'BOOLEAN'); mod.object = cut; mod.operation = 'DIFFERENCE'; mod.solver = 'EXACT'
    bpy.context.view_layer.objects.active = body; bpy.ops.object.modifier_apply(modifier='arch')
    bpy.data.objects.remove(cut)
    # arch liner (black inner tube) so you cannot see into the body
    bpy.ops.mesh.primitive_cylinder_add(radius=WR + 0.07, depth=1.7, location=(0, ay, WR), rotation=(0, math.pi / 2, 0), vertices=48, end_fill_type='NOTHING')
    liner = bpy.context.object; liner.name = 'ArchLiner'; liner.data.materials.append(M['Black'])
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.mesh.flip_normals(); bpy.ops.object.mode_set(mode='OBJECT')
    # keep only the upper half of the liner
    bm = bmesh.new(); bm.from_mesh(liner.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x < -0.02 * 0 and False], context='VERTS')
    bm.to_mesh(liner.data); bm.free()

def box(name, loc, size, m, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.object; o.name = name; o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        b = o.modifiers.new('bev', 'BEVEL'); b.width = bevel; b.segments = 3
        bpy.ops.object.modifier_apply(modifier='bev')
    o.data.materials.append(M[m]); return o

f0 = ST[0]; fl = ST[-1]
y_front, y_rear = f0[0], fl[0]
s = 1.0 if VARIANT == 'sedan' else 1.0
zl = 0.68 if VARIANT != 'suv' else 0.86
for side in (1, -1):
    box('Headlight', (side * 0.62, y_front + 0.09, zl), (0.34, 0.12, 0.11), 'Head', 0.02)
    box('Taillight', (side * 0.64, y_rear - 0.06, zl + 0.2), (0.32, 0.1, 0.1), 'Tail', 0.02)
    box('Mirror', (side * 1.0, -0.52, ST[5][3] + 0.06), (0.16, 0.08, 0.1), 'Paint', 0.02)
    box('DoorHandle', (side * 0.94, -0.05, ST[5][3] - 0.08), (0.03, 0.16, 0.03), 'Chrome', 0.008)
    box('DoorHandle', (side * 0.94, 0.75, ST[5][3] - 0.07), (0.03, 0.16, 0.03), 'Chrome', 0.008)
box('Grille', (0, y_front + 0.03, zl - 0.12), (0.8, 0.06, 0.18), 'Black', 0.02)
box('BumperF', (0, y_front + 0.06, 0.34), (1.5, 0.12, 0.14), 'Black', 0.03)
box('BumperR', (0, y_rear - 0.05, 0.38), (1.5, 0.12, 0.14), 'Black', 0.03)
box('PlateF', (0, y_front + 0.0, 0.48), (0.5, 0.02, 0.12), 'Plate')
box('PlateR', (0, y_rear - 0.0, 0.62), (0.5, 0.02, 0.12), 'Plate')
gy = [st for st in ST if st[5]]
for side in (1, -1):  # B-pillars
    box('BPillar', (side * (gy[1][6] + 0.13), (gy[0][0] + gy[-1][0]) / 2 + 0.05, (gy[1][3] + gy[1][5]) / 2), (0.06, 0.1, gy[1][5] - gy[1][3] - 0.02), 'Black', 0.01, rot=(0, side * math.radians(-14), 0))
if POLICE:
    box('LightbarBase', (0, 0.1, gy[1][5] + 0.04), (1.1, 0.25, 0.06), 'Black', 0.02)
    box('LightbarRed', (0.3, 0.1, gy[1][5] + 0.1), (0.45, 0.22, 0.08), 'LightRed', 0.02)
    box('LightbarBlue', (-0.3, 0.1, gy[1][5] + 0.1), (0.45, 0.22, 0.08), 'LightBlue', 0.02)
box('SideSkirtL', (0.92, 0, 0.27), (0.06, 1.9, 0.1), 'Black', 0.02)
box('SideSkirtR', (-0.92, 0, 0.27), (0.06, 1.9, 0.1), 'Black', 0.02)
# Interior (driver on +X side, Blender left when facing -Y)
belt = ST[5][3]
box('Dash', (0, -0.72, belt - 0.05), (1.7, 0.4, 0.25), 'Interior', 0.04)
for sx in (0.4, -0.4):
    box('SeatBase', (sx, 0.05, 0.48), (0.5, 0.5, 0.14), 'Interior', 0.05)
    box('SeatBack', (sx, 0.3, 0.8), (0.5, 0.12, 0.62), 'Interior', 0.05, rot=(math.radians(-12), 0, 0))
box('RearSeat', (0, 0.85, 0.5), (1.5, 0.5, 0.16), 'Interior', 0.05)
box('RearBack', (0, 1.1, 0.8), (1.5, 0.12, 0.55), 'Interior', 0.05, rot=(math.radians(-15), 0, 0))
box('Floor', (0, 0.1, 0.3), (1.7, 2.6, 0.04), 'Interior')
bpy.ops.mesh.primitive_torus_add(location=(0.4, -0.5, belt + 0.05), rotation=(math.radians(65), 0, 0), major_radius=0.19, minor_radius=0.022, major_segments=40, minor_segments=10)
wheel = bpy.context.object; wheel.name = 'SteeringWheel'; wheel.data.materials.append(M['Black'])
box('SteeringColumn', (0.4, -0.6, belt - 0.02), (0.05, 0.25, 0.05), 'Black', 0.0, rot=(math.radians(-25), 0, 0))

# Join everything except the steering wheel into the body
for o in bpy.data.objects: o.select_set(o.type == 'MESH' and o.name != 'SteeringWheel')
bpy.context.view_layer.objects.active = body; bpy.ops.object.join()
body.name = 'CarBody'
bpy.ops.object.select_all(action='DESELECT')
for o in (body, wheel): o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f'{VARIANT}_body.glb'), export_format='GLB', use_selection=True, export_yup=True)

# Wheel: lathed tyre + rim with spokes, axis along X
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete()
prof = [(0.22, -0.10), (0.30, -0.115), (WR - 0.02, -0.11), (WR, -0.08), (WR, 0.08), (WR - 0.02, 0.11), (0.30, 0.115), (0.22, 0.10)]
bm = bmesh.new(); seg = 48; rings = []
for i in range(seg):
    a = 2 * math.pi * i / seg
    rings.append([bm.verts.new((x, r * math.cos(a), r * math.sin(a))) for r, x in prof])
for i in range(seg):
    j = (i + 1) % seg
    for k in range(len(prof) - 1):
        bm.faces.new((rings[i][k], rings[i][k + 1], rings[j][k + 1], rings[j][k]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
me = bpy.data.meshes.new('Tire'); bm.to_mesh(me); bm.free()
tire = bpy.data.objects.new('Tire', me); bpy.context.collection.objects.link(tire); me.materials.append(M['Tire'])
bpy.context.view_layer.objects.active = tire; tire.select_set(True); bpy.ops.object.shade_smooth()
bpy.ops.mesh.primitive_cylinder_add(radius=0.225, depth=0.17, rotation=(0, math.pi / 2, 0), vertices=40)
rim = bpy.context.object; rim.data.materials.append(M['Rim'])
for i in range(6):
    a = 2 * math.pi * i / 6
    bpy.ops.mesh.primitive_cube_add(location=(0.09, 0.12 * math.cos(a), 0.12 * math.sin(a)), rotation=(a, 0, 0))
    sp = bpy.context.object; sp.scale = (0.02, 0.025, 0.11); bpy.ops.object.transform_apply(scale=True); sp.data.materials.append(M['Chrome'])
bpy.ops.mesh.primitive_cylinder_add(radius=0.05, depth=0.05, location=(0.1, 0, 0), rotation=(0, math.pi / 2, 0))
bpy.context.object.data.materials.append(M['Chrome'])
for o in bpy.data.objects: o.select_set(True)
bpy.context.view_layer.objects.active = tire; bpy.ops.object.join()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f'{VARIANT}_wheel.glb'), export_format='GLB', use_selection=True, export_yup=True)
print('CAR', VARIANT, 'axles', axles, 'wheel_radius', WR)

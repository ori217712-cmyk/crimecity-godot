"""Retarget CMU BVH clips onto an MPFB cmu_mb rig, bake in-place loops, export GLB with all actions.
Usage: blender -b human.blend -P retarget.py -- <bvh_dir> <out.glb> <clips.json>
clips.json: {"walk": {"file": "02_01", "loop": true, "min": 0.8, "max": 1.4}, ...}"""
import bpy, sys, json, math, os
from mathutils import Matrix, Quaternion, Vector
argv = sys.argv[sys.argv.index('--') + 1:]
bvh_dir, out, clips = argv[0], argv[1], json.load(open(argv[2]))
FPS = 30
tgt = bpy.data.objects['Human']
sc = bpy.context.scene
sc.render.fps = FPS

def chain_len(arm, names):
    return sum(arm.data.bones[n].length for n in names)

def rot3(m):
    return m.to_3x3().normalized()

order = []  # target bones parents-first
def walk_bones(b):
    order.append(b.name)
    for c in b.children: walk_bones(c)
for b in tgt.data.bones:
    if b.parent is None: walk_bones(b)

tgt_rest = {b.name: rot3(b.matrix_local) for b in tgt.data.bones}
tgt_rest_full = {b.name: b.matrix_local.copy() for b in tgt.data.bones}
tgt_world_rot = rot3(tgt.matrix_world)
for pb in tgt.pose.bones: pb.rotation_mode = 'QUATERNION'

LEG = ['LeftUpLeg', 'LeftLeg', 'LeftFoot']
report = {}
for name, cfg in clips.items():
    bpy.ops.import_anim.bvh(filepath=os.path.join(bvh_dir, cfg['file'] + '.bvh'), axis_forward='-Z', axis_up='Y',
                            rotate_mode='NATIVE', update_scene_fps=False, update_scene_duration=False, global_scale=1.0)
    src = bpy.context.object
    act = src.animation_data.action
    f0, f1 = [int(x) for x in act.frame_range]
    src_fps = round(1.0 / cfg.get('frame_time', 1 / 120))
    step = max(1, src_fps // FPS)
    scale = chain_len(tgt, LEG) / chain_len(src, LEG)
    src_rest = {b.name: rot3(src.matrix_world @ b.matrix_local) for b in src.data.bones}

    # Facing: rotate source so its left arm points like the target's (+X when facing -Y).
    sl = (src.matrix_world @ src.data.bones['LeftArm'].matrix_local).to_3x3() @ Vector((0, 1, 0))
    tl = tgt_rest['LeftArm'] @ Vector((0, 1, 0))
    a_src = math.atan2(sl.y, sl.x); a_tgt = math.atan2(tl.y, tl.x)
    F = Matrix.Rotation(a_tgt - a_src, 3, 'Z')

    frames = list(range(f0, f1 + 1, step))
    if 'start' in cfg: frames = [f for f in frames if f >= f0 + cfg['start'] * src_fps]
    if 'end' in cfg: frames = [f for f in frames if f <= f0 + cfg['end'] * src_fps]
    samples = []
    lefts = []
    for f in frames:
        sc.frame_set(f)
        mw = src.matrix_world
        lefts.append(F @ ((mw @ src.pose.bones['LeftUpLeg'].head) - (mw @ src.pose.bones['RightUpLeg'].head)))
        rots = {pb.name: F @ rot3(src.matrix_world @ pb.matrix) for pb in src.pose.bones}
        hip = F @ (src.matrix_world @ src.pose.bones['Hips'].head) * scale
        samples.append((rots, hip))

    # Heading correction for locomotion: travel direction -> -Y (character forward).
    if cfg.get('loop') and cfg.get('locomotion'):
        d = samples[-1][1] - samples[0][1]
        H = Matrix.Rotation(math.atan2(-1, 0) - math.atan2(d.y, d.x), 3, 'Z')
        samples = [({k: H @ v for k, v in r.items()}, H @ h) for r, h in samples]
    else:
        H = None  # stationary: decided after the loop segment is chosen

    # Loop extraction: best matching frame pair within [min,max] seconds.
    a, b = 0, len(samples) - 1
    if cfg.get('loop'):
        keys = ['LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg', 'LeftArm', 'RightArm', 'Hips']
        def dist(i, j):
            return sum(samples[i][0][k].to_quaternion().rotation_difference(samples[j][0][k].to_quaternion()).angle for k in keys) \
                + abs(samples[i][1].z - samples[j][1].z) * 5
        lo, hi = int(cfg.get('min', 0.8) * FPS), int(cfg.get('max', 1.6) * FPS)
        best = (1e9, 0, len(samples) - 1)
        for i in range(0, max(1, len(samples) - lo)):
            for j in range(i + lo, min(len(samples), i + hi + 1)):
                dd = dist(i, j)
                if dd < best[0]: best = (dd, i, j)
        _, a, b = best
        report[name + '_loop_error'] = round(best[0], 3)
    seg = samples[a:b + 1]
    if H is None:
        # Stationary clips: the actor can face anywhere in the capture volume. Turn the used segment so
        # the pelvis left axis (averaged over the segment) points +X, i.e. the character faces -Y.
        L = sum(lefts[a:b + 1], Vector((0, 0, 0)))
        H = Matrix.Rotation(-math.atan2(L.y, L.x), 3, 'Z')
        seg = [({k: H @ v for k, v in r.items()}, H @ h) for r, h in seg]
        Lc = H @ L
    else:
        Lc = H @ sum(lefts[a:b + 1], Vector((0, 0, 0)))
    report[name + '_facing_deg'] = round(math.degrees(math.atan2(Lc.y, Lc.x)), 1)

    # Root motion: measure speed, strip horizontal travel, keep vertical bob.
    travel = (seg[-1][1] - seg[0][1]); travel.z = 0
    dur = (len(seg) - 1) / FPS
    speed = travel.length / dur if dur > 0 else 0
    report[name] = {'frames': len(seg), 'seconds': round(dur, 3), 'speed_mps': round(speed, 3)}
    origin = seg[0][1].copy()

    tgt.animation_data_create()
    action = bpy.data.actions.new(name)
    tgt.animation_data.action = action
    for fi, (rots, hip) in enumerate(seg):
        t = fi / max(1, len(seg) - 1)
        desired = {}
        for bn in order:
            bone = tgt.data.bones[bn]
            parent = bone.parent
            if bn in rots and bn in src_rest:
                Rt = tgt_world_rot.inverted() @ rots[bn] @ (F @ src_rest[bn] if True else None).inverted() @ (tgt_world_rot @ tgt_rest[bn])
                # rots[] already include F (and H); src_rest needs the same F (H only applies to posed motion).
                Rt = tgt_world_rot.inverted() @ rots[bn] @ (H @ F @ src_rest[bn]).inverted() @ H @ tgt_world_rot @ tgt_rest[bn]
            else:
                Rt = desired[parent.name] @ tgt_rest[parent.name].inverted() @ tgt_rest[bn] if parent else tgt_rest[bn]
            desired[bn] = Rt
            if parent:
                basis = tgt_rest[bn].inverted() @ tgt_rest[parent.name] @ desired[parent.name].inverted() @ Rt
            else:
                basis = tgt_rest[bn].inverted() @ Rt
            pb = tgt.pose.bones[bn]
            q = basis.to_quaternion()
            if fi and pb.rotation_quaternion.dot(q) < 0: q.negate()  # keep hemisphere continuous
            pb.rotation_quaternion = q
            pb.keyframe_insert('rotation_quaternion', frame=fi + 1, group=bn)
            if parent is None:
                p = hip.copy()
                if cfg.get('loop'):
                    p -= travel * t  # remove net travel linearly: seamless in-place loop
                p.x -= origin.x; p.y -= origin.y
                if not cfg.get('keep_xy'):
                    pass
                rest_t = tgt_rest_full[bn].to_translation()
                pb.location = tgt_rest[bn].inverted() @ (p - rest_t)
                pb.keyframe_insert('location', frame=fi + 1, group=bn)
    if cfg.get('loop'):
        for fc in action.fcurves:
            for kp in fc.keyframe_points: kp.interpolation = 'LINEAR'
    track = tgt.animation_data.nla_tracks.new(); track.name = name
    track.strips.new(name, 1, action)
    tgt.animation_data.action = None
    bpy.data.objects.remove(src)
    print('CLIP', name, report[name])

for pb in tgt.pose.bones:
    pb.rotation_quaternion = Quaternion(); pb.location = Vector()
for img in bpy.data.images:
    if img.size[0] > 1024: img.scale(1024, 1024 * img.size[1] // img.size[0])
json.dump(report, open(out.replace('.glb', '_anims.json'), 'w'), indent=1)
os.makedirs('/opt/build/chars/blend', exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join('/opt/build/chars/blend', os.path.basename(out).replace('.glb', '_anim.blend')))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_yup=True, export_skins=True, export_morph=False, export_force_sampling=True,
                          export_image_format='WEBP', export_image_quality=85)
print('EXPORTED', out, os.path.getsize(out))

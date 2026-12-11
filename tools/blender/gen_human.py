"""Generate one rigged, clothed CC0 human with MPFB and export it as GLB.
Usage: blender -b -P gen_human.py -- <seed> <out.glb> [male|female]
Rig: MPFB 'cmu_mb' (31 bones, names match the CMU mocap BVH set)."""
import bpy, sys, os, random
argv = sys.argv[sys.argv.index('--') + 1:]
seed, out = int(argv[0]), argv[1]
sex = argv[2] if len(argv) > 2 else ('male' if seed % 2 == 0 else 'female')
ROLE = argv[3] if len(argv) > 3 else 'civilian'
rng = random.Random(seed)

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.locationservice import LocationService
from bl_ext.user_default.mpfb.services.exportservice import ExportService
D = LocationService.get_user_data()
def asset(kind, name, ext): return os.path.join(D, kind, name, name + ext)

for o in list(bpy.data.objects): bpy.data.objects.remove(o)

race = [rng.random() for _ in range(3)]
dominant = rng.randrange(3); race[dominant] += 2.0
tot = sum(race)
macro = {
    "gender": rng.uniform(0.85, 1.0) if sex == 'male' else rng.uniform(0.0, 0.15),
    "age": rng.uniform(0.35, 0.75), "muscle": rng.uniform(0.3, 0.8), "weight": rng.uniform(0.3, 0.75),
    "proportions": rng.uniform(0.4, 0.8), "height": rng.uniform(0.5, 0.9) if sex == "male" else rng.uniform(0.35, 0.75), "cupsize": rng.uniform(0.3, 0.7), "firmness": 0.5,
    "race": {"african": race[0] / tot, "asian": race[1] / tot, "caucasian": race[2] / tot},
}
basemesh = HumanService.create_human(macro_detail_dict=macro, feet_on_ground=True, scale=0.1)
HumanService.add_builtin_rig(basemesh, "cmu_mb")

ages = 'young' if macro['age'] < 0.55 else 'middleage'
races = ['african', 'asian', 'caucasian']
skin = f"{ages}_{races[dominant]}_{sex}"

def add(kind, name, asset_type="Clothes"):
    ext = '.proxy' if kind == 'proxymeshes' else '.mhclo'
    HumanService.add_mhclo_asset(asset(kind, name, ext), basemesh, asset_type=asset_type, subdiv_levels=0, material_type="GAMEENGINE")

add('proxymeshes', 'male_generic' if sex == 'male' else 'female_generic', 'Proxymeshes')
proxy = next(o for o in basemesh.parent.children if o.type == 'MESH' and 'generic' in o.name)
HumanService.set_character_skin(asset('skins', skin, '.mhmat'), basemesh, bodyproxy=proxy, skin_type="GAMEENGINE")
HumanService.add_mhclo_asset(os.path.join(D, 'eyes', 'low-poly', 'low-poly.mhclo'), basemesh, asset_type='Eyes', subdiv_levels=0, material_type="GAMEENGINE")
add('eyebrows', rng.choice(['eyebrow001', 'eyebrow006', 'eyebrow008', 'eyebrow010']), 'Eyebrows')

if sex == 'male':
    hair = rng.choice(['short01', 'short02', 'short03', 'short04', 'afro01'])
    if rng.random() < 0.3:
        outfit = [rng.choice(['male_casualsuit01', 'male_casualsuit02', 'male_casualsuit03', 'male_casualsuit04', 'male_casualsuit06', 'male_worksuit01'])]
    else:
        outfit = [rng.choice(['elvs_crude_t-shirt_male', 'namuhekam_male_polo_shirt', 'elvs_male_shirt_untucked_bd1', 'elvs_hooded_sweat_jacket1', 'ews_striped_shirt', 'mindfront_knitted_sweater_01']),
                  rng.choice(['punkduck_male_classic_jeans', 'elvs_jeans_straight_leg', 'elvs_male_trouser', 'mindfront_male_trousers_1', 'cortu_cargo_pants'])]
    outfit.append(rng.choice(['culturalibre_sneakers', 'punkduck_running_shoes_01', 'toigo_ankle_boots_male', 'mindfront_shoes_oxford_male', 'shoes02']))
else:
    hair = rng.choice(['bob01', 'bob02', 'braid01', 'long01', 'ponytail01', 'afro01'])
    if rng.random() < 0.3:
        outfit = [rng.choice(['female_casualsuit01', 'female_casualsuit02', 'female_elegantsuit01', 'female_sportsuit01'])]
    else:
        outfit = [rng.choice(['joepal_crude_t-shirt_female', 'toigo_basic_tucked_t-shirt', 'punkduck_lace_up_blouse', 'janexx_old_female_sweater', 'mindfront_knitted_sweater_02', 'toigo_fisherman_sweater']),
                  rng.choice(['punkduck_female_tight_jeans', 'mindfront_female_trousers_1', 'toigo_wool_pants', 'dressupdoc_domsjeans1'])]
    outfit.append(rng.choice(['toigo_ankle_boots_female', 'punkduck_comfortable_sneakers', 'toigo_flats', 'mindfront_shoes_oxford_female']))
if ROLE == 'police':
    outfit = ['male_worksuit01', 'toigo_ankle_boots_male'] if sex == 'male' else ['female_sportsuit01', 'toigo_ankle_boots_female']
    hair = 'short02' if sex == 'male' else 'ponytail01'
add('hair', hair, 'Hair')
for c in outfit: add('clothes', c)

ExportService.bake_modifiers_remove_helpers(basemesh, bake_masks=True, bake_subdiv=False, remove_helpers=True, also_proxy=True)

rig = basemesh.parent
for o in list(bpy.data.objects):
    if o.type == 'MESH' and o.parent == rig and o.get('mpfb_is_basemesh', None) is None and o.name.startswith('Human') is False:
        pass
# Hide the full-res basemesh: the proxy body replaces it.
proxies = [o for o in rig.children if o.type == 'MESH' and 'proxy' in o.name.lower() or 'generic' in o.name.lower()]
if proxies: bpy.data.objects.remove(basemesh)
for o in rig.children:
    if o.type == 'MESH' and o.data.shape_keys:
        o.shape_key_clear()
print('CHILDREN', [(o.name, len(o.data.polygons)) for o in rig.children if o.type == 'MESH'])
print('BONES', len(rig.data.bones), 'HEIGHT', max((rig.matrix_world @ v.co).z for o in rig.children if o.type=='MESH' for v in o.data.vertices))
rig.name = 'Human'
bpy.ops.wm.save_as_mainfile(filepath=out.replace('.glb', '.blend'))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=False, export_animations=False,
                          export_apply=False, export_yup=True, export_skins=True, export_morph=False)
print('EXPORTED', out, os.path.getsize(out))

"""Puts the finished equipment pictures into the app, as EquipmentArt/<typeId>. It replaces the whole folder, and stops if one is missing."""
import json, os, shutil
from PIL import Image; import pillow_heif
H = os.path.dirname(os.path.abspath(__file__)); R = H + '/../..'; F = H + '/build/equipment'; A = R + '/Compound/SupportingFiles/Assets.xcassets/EquipmentArt'
ids = [i['typeId'] for v in json.load(open(R + '/contracts/firestore/gym_equipment_catalogue.json')).values() for i in v]
assert len(set(ids)) == len(ids); missing = [f'{i}-{t}' for i in ids for t in ('light', 'dark') if not os.path.exists(f'{F}/{i}-{t}.png')]; assert not missing, missing
def write(d, x): open(d + '/Contents.json', 'w').write(json.dumps(x, indent=2, separators=(',', ' : ')) + '\n')
INFO = dict(author='xcode', version=1); shutil.rmtree(A, ignore_errors=True); os.makedirs(A); write(A, dict(info=INFO, properties={'provides-namespace': True}))
for i in ids:
    d = f'{A}/{i}.imageset'; os.makedirs(d); images = []
    for t in ('light', 'dark'):
        im = Image.open(f'{F}/{i}-{t}.png').convert('RGBA'); assert im.size == (600, 600), (i, im.size)
        pillow_heif.from_pillow(im).save(f'{d}/{i}-{t}.heic', quality=60); x = dict(filename=f'{i}-{t}.heic', idiom='universal')
        if t == 'dark': x['appearances'] = [dict(appearance='luminosity', value='dark')]
        images.append(x)
    write(d, dict(images=images, info=INFO))
print(len(ids), 'packed')

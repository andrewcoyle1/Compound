"""Draws the equipment: equipment_render.py WORKER OF [id ...]. Each in light and dark, cut out, 600 px, into build/equipment/. It resumes: delete a picture to draw it again."""
import os, sys, numpy as np, bpy
from mathutils import Vector
from scene import mat, B
from rig import D
import equipment
COLORS = dict(light=dict(metal=('#B9B9C2', .28, .9), plate=('#1B1B1F', .5), hub=('#B2B2BC', .5), hole=('#83838E', .6), pad=('#34343A', .6), frame=('#8C8C97', .45)),
              dark=dict(metal=('#C4C4CE', .28, .9), plate=('#ECECF1', .5), hub=('#8A8A95', .4), hole=('#3A3A40', .6), pad=('#CDCDD6', .6), frame=('#6C6C77', .4)))
def draw(id, theme, out, size=600):
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene
    equipment.draw(id, {n: mat(n, *v) for n, v in COLORS[theme].items()}); bpy.context.view_layer.update()
    P = np.concatenate([np.array([o.matrix_world @ v.co for v in o.data.vertices]) for o in sc.objects if o.type == 'MESH']); az, el = equipment.ITEMS[id][0]
    d = np.array([np.sin(az * D) * np.cos(el * D), np.cos(az * D) * np.cos(el * D), np.sin(el * D)]); r = np.cross([0, 0, 1.], d); r /= np.linalg.norm(r); u = np.cross(d, r)
    c = (P.min(0) + P.max(0)) / 2; s = np.linalg.norm(P.max(0) - P.min(0)); far = 4.5 * s
    for _ in range(3): # perspective moves the middle a little
        z = (far - (P - c) @ d) / far; x, y = (P - c) @ r / z, (P - c) @ u / z; c = c + r * (x.min() + x.max()) / 2 + u * (y.min() + y.max()) / 2
    span = max(np.ptp(x), np.ptp(y)) * 1.04
    cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co; co.location = c + d * far; co.rotation_euler = Vector(-d).to_track_quat('-Z', 'Y').to_euler(); cam.lens = 36 * far / span; cam.sensor_width = 36; cam.clip_start = .001
    q = span / 1.9; g = 1.05 if theme == 'light' else .8 # the exercise pictures' light, as large as the thing is
    for p, e, w in ((d * 2.2 - r * 2.6 + u * 2.6, 190, 1.6), (-d * 2.2 + r * 2.4 + u * 1.8, 260, 1.2), (d * 2 + r * 3 - u * .2, 45, 2.5), (-d * 2.4 - r * 2.6 + u * .6, 120, 1.0)):
        l = bpy.data.lights.new('l', 'AREA'); l.energy = e * g * q * q; l.size = w * q; o = bpy.data.objects.new('l', l); sc.collection.objects.link(o); o.location = c + p * q; o.rotation_euler = Vector(-p).to_track_quat('-Z', 'Y').to_euler()
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; w.node_tree.nodes['Background'].inputs[0].default_value = (1, 1, 1, 1); w.node_tree.nodes['Background'].inputs[1].default_value = .55 if theme == 'light' else .35
    R = sc.render; R.engine = 'CYCLES'; R.threads_mode = 'FIXED'; R.threads = 1; sc.cycles.samples = int(os.environ.get('SPP', 16)); sc.cycles.use_denoising = True; sc.cycles.max_bounces = 4; R.film_transparent = True; R.resolution_x = R.resolution_y = size; R.image_settings.file_format = 'PNG'; R.image_settings.color_mode = 'RGBA'; sc.view_settings.view_transform = 'Standard'; R.filepath = out; bpy.ops.render.render(write_still=True)
if __name__ == '__main__':
    w, n = int(sys.argv[1]), int(sys.argv[2]); O = B + '/equipment'; os.makedirs(O, exist_ok=True); S = int(os.environ.get('SIZE', 600))
    for id in (sys.argv[3:] or list(equipment.ITEMS))[w::n]:
        for t in os.environ.get('THEMES', 'light dark').split():
            p = f'{O}/{id}-{t}.png'
            if not os.path.exists(p): draw(id, t, p, S)

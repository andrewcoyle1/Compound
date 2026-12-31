# Exercise art

These scripts draw every picture and moving rep in the exercise library. Nothing is traced or bought: each
exercise is a skeleton posed at both ends of a rep, a body grown round it, and equipment made of simple shapes.
Blender renders it.

| File | What it holds |
|---|---|
| `cat136.py` | Every exercise: its two poses, camera and equipment. Its muscles come from the catalogue |
| `kits.py` | The equipment: bars, dumbbells, benches, racks, cable towers, machines |
| `lifts.py` | How a pose turns into the next one, through the rep |
| `rig.py` | The skeleton, the body and the clothes |
| `scene.py` | Light, materials and camera, and one picture |
| `render.py` | All pictures: 13 frames a rep, light and dark |
| `pack.py` | Puts finished pictures into the app and the widget |

## Add or change an exercise

1. Add it to `contracts/catalogue/PrebuiltExercises.json` and its copies, as for any exercise.
2. Add its `E(…)` line to `cat136.py`. One with no `image_url` also needs a line in
   `Constants.libraryPictures`.
3. Delete that exercise's files from `build/` and `Compound/SupportingFiles/ExerciseMoves/`, if it had any.
4. Run it, then look at every frame in light and dark:

```bash
python3.13 -m venv build/art && build/art/bin/pip install bpy numpy numba scipy scikit-image pillow imagequant
build/art/bin/python scripts/exercise-art/render.py 0 1    # worker 0 of 1; it carries on where it stopped
build/art/bin/python scripts/exercise-art/pack.py
```

All 136 take about three hours on four cores, as four workers (`render.py 0 4` to `render.py 3 4`).
`ExerciseMoveTests` fails when a library exercise lacks a picture or a moving rep.

The indigo is the muscle map's: strong for the muscles an exercise is for, soft for those that help.

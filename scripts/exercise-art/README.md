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
| `equipment.py` | Every piece of equipment a gym can have, alone: one `K(…)` line for each `typeId` of the equipment catalogue |
| `equipment_render.py` | Renders those, in light and dark |
| `equipment_pack.py` | Puts them into the app |
| `body_map.py` | Draws the muscle map's man and woman and writes their shapes into the app |

## Add or change an exercise

1. Add it to `contracts/catalogue/PrebuiltExercises.json` and its copies, as for any exercise.
2. Add its `E(…)` line to `cat136.py`. One with no `image_url` also needs a line in
   `Constants.libraryPictures`.
3. Delete that exercise's files from `build/` and `Compound/SupportingFiles/ExerciseMoves/`, if it had any.
4. Run it, then look at every frame in light and dark:

```bash
python3.13 -m venv build/art && build/art/bin/pip install bpy numpy numba scipy scikit-image pillow pillow-heif imagequant
build/art/bin/python scripts/exercise-art/render.py 0 1    # worker 0 of 1; it carries on where it stopped
build/art/bin/python scripts/exercise-art/pack.py
```

## The man and the woman

Every exercise has both. They share one skeleton and one catalogue, so a pose is written once; `MAN` and `WOMAN` in `rig.py` hold
what differs. Add `female` to draw and pack the woman (`render.py 0 1 female`, `pack.py female`). Her pictures are named with
`-woman` at the end, and `BodyFigure.picture` picks them. `body_map.py` writes the muscle map's shapes for both.
Both are healthy and active, not bodybuilders.

All 136 of one figure take about three hours on four cores, as four workers (`render.py 0 4` to `render.py 3 4`).
`ExerciseMoveTests` fails when a library exercise lacks a picture or a moving rep.

The indigo is the muscle map's: strong for the muscles an exercise is for, soft for those that help.

## Equipment

The gym's own pictures have no lifter: `equipment.py` draws each thing alone, in the same light, black in light mode and white in
dark. A machine that comes with a weight stack and with plates is one drawing with two ways to load it.

To add or change one: write its `K(…)` line, delete its two files from `build/equipment/`, then

```bash
for w in 0 1 2 3; do build/art/bin/python scripts/exercise-art/equipment_render.py $w 4 & done; wait
build/art/bin/python scripts/exercise-art/equipment_pack.py
```

All 171 take about ten minutes on four cores. `SIZE=300 SPP=10` makes a quick draft. `EquipmentArtTests` fails when something in
the catalogue has no picture.

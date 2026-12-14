# LeafDoc training data

```
data/
├── campus_leaves/          ← YOUR photos go here (one folder per class)
│   ├── Tomato___healthy/
│   ├── Tomato___Early_blight/
│   ├── Tomato___Late_blight/
│   ├── Potato___healthy/
│   ├── Potato___Early_blight/
│   ├── Pepper,_bell___healthy/
│   └── Pepper,_bell___Bacterial_spot/
└── pv_src/                 ← PlantVillage subset (downloaded, not in git)
```

The folder names must match the `CLASSES` list at the top of
`train_tiny_model.py` exactly, including the `___` and the comma in `Pepper,_bell`.

## Why take campus photos?

PlantVillage photos were taken in a lab: one leaf, a plain grey background and
even lighting. LeafDoc will see real leaves photographed with a phone. Adding even
30–50 real photos per class helps the model handle that change (called
*domain shift*). The benchmark then also reports accuracy **on your photos
only**, which is the most honest measure of how LeafDoc will do in the field.

## How many photos?

- **Aim for 30–50 per class.** 20 is a usable minimum.
- 20% of each class is held back for validation automatically, so with 40
  photos the model trains on 32 and is tested on 8.
- It's fine to photograph only some classes (for example, only the plants
  growing on campus). Empty folders are skipped.

## How to take them

| Do | Avoid |
|---|---|
| One leaf per photo, filling most of the frame | Several overlapping leaves |
| Plain background: a sheet of white or grey paper behind the leaf | Busy backgrounds (soil, other plants) |
| Bright, even light (shade outdoors, or near a window) | Direct harsh sun, strong shadows, flash glare |
| Leaf in the centre (the model only sees the centre square) | Leaf at the edge of the frame |
| A few angles and distances of the same leaf | 40 identical shots of one leaf |
| Different leaves from different plants | Only one plant per class |

**Best of all:** take them with the same phone you will use for the demo,
since that is the camera the model's inputs will come from.

## File format and naming

- **JPG or PNG only.** iPhones save HEIC by default, which the pipeline cannot
  read. Before shooting, set *Settings → Camera → Formats → Most Compatible*.
  Photos you've already taken can be exported or AirDropped as JPG.
- Any file name works. A consistent one helps you keep track, e.g.
  `tomato_earlyblight_001.jpg`, `tomato_earlyblight_002.jpg`.
- Any resolution works. Images are center-cropped to a square and shrunk to
  64×64 automatically.
- Put each photo in the folder of the disease it actually has. **If you're not
  sure of the diagnosis, leave the photo out.** Wrong labels hurt more than
  missing photos.

## Then retrain (one command)

```bash
cd tinyml
SSL_CERT_FILE=$(.venv/bin/python -m certifi) .venv/bin/python merge_and_retrain.py --data_dir data/pv_src/raw/color
```

In Colab: zip `campus_leaves/`, upload it, unzip it into `data/`, and run
`!python merge_and_retrain.py`.

The script retrains, re-quantizes, prints the new benchmark (including a
**campus-only accuracy** row), and copies the new `model_data.h/.cc` into
`esp32_firmware/leafdoc/` (and `leafdoc_cam/`). Then reflash the ESP32.

## Re-downloading the PlantVillage subset

`pv_src/` is git-ignored. To recreate it, fetching only the classes LeafDoc uses (~300 MB):

```bash
cd tinyml/data
git clone --depth 1 --filter=blob:none --sparse https://github.com/spMohanty/PlantVillage-Dataset pv_src
cd pv_src
git sparse-checkout set --no-cone '/raw/color/Tomato___healthy/' '/raw/color/Tomato___Early_blight/' \
  '/raw/color/Tomato___Late_blight/' '/raw/color/Potato___healthy/' '/raw/color/Potato___Early_blight/' \
  '/raw/color/Pepper,_bell___healthy/' '/raw/color/Pepper,_bell___Bacterial_spot/'
# the 10 crops used for the "Other_leaf" class (OTHER_LEAF_SOURCES in train_tiny_model.py)
git sparse-checkout add '/raw/color/Apple___Apple_scab/' '/raw/color/Grape___healthy/' \
  '/raw/color/Grape___Black_rot/' '/raw/color/Corn_(maize)___Common_rust_/' '/raw/color/Strawberry___healthy/' \
  '/raw/color/Strawberry___Leaf_scorch/' '/raw/color/Peach___healthy/' \
  '/raw/color/Cherry_(including_sour)___healthy/' '/raw/color/Raspberry___healthy/' '/raw/color/Squash___Powdery_mildew/'
```

If you change `CLASSES`, add those folder names to the `sparse-checkout`
command, and create matching folders in `campus_leaves/`.

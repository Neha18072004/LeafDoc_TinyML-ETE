"""
LeafDoc — merge campus photos with PlantVillage and retrain (one command)
=========================================================================

Drop your own leaf photos into tinyml/data/campus_leaves/<class_name>/ and run:

    python merge_and_retrain.py --data_dir data/pv_src/raw/color      # local
    !python merge_and_retrain.py                                       # Colab (Kaggle layout)

What it does:
  1. Loads the PlantVillage subset exactly like train_tiny_model.py
  2. Loads every photo in data/campus_leaves/<class>/ (jpg / jpeg / png)
  3. Splits the campus photos 80/20 per class: 80% join training, 20% join
     validation, so the benchmark also reports accuracy on YOUR photos
  4. Repeats the campus training photos CAMPUS_REPEAT times (oversampling),
     because ~40 photos would otherwise be drowned out by ~1000 PlantVillage
     images per class. Augmentation makes every repeat look slightly different.
  5. Runs the full train -> INT8 quantize -> C export -> benchmark pipeline and
     copies the new model_data.h/.cc into esp32_firmware/leafdoc/ (and leafdoc_cam/)

If the campus folders are empty it simply trains on PlantVillage alone, so the
script can be tested before any photos exist.

All train_tiny_model.py flags also work here (--epochs, --model_type, ...).
"""

import argparse
from pathlib import Path

import train_tiny_model as T

CAMPUS_DIR = T.BASE_DIR / "data" / "campus_leaves"
CAMPUS_VAL_SPLIT = 0.2   # share of campus photos held out for validation
CAMPUS_REPEAT = 5        # how many times each campus training photo is repeated
MIN_PHOTOS_WARNING = 10  # warn if a class has fewer campus photos than this


def main():
    p = argparse.ArgumentParser(add_help=False)
    p.add_argument("--campus_dir", default=str(CAMPUS_DIR))
    p.add_argument("--campus_repeat", type=int, default=CAMPUS_REPEAT)
    own, _ = p.parse_known_args()
    args = T.parse_args()        # the shared flags (--data_dir, --epochs, ...)

    # 1. PlantVillage
    pv_train, pv_val = T.load_plantvillage(args)

    # 2. Campus photos
    campus_dir = Path(own.campus_dir)
    print(f"\n📷 Campus photos: {campus_dir}")
    unsupported = [f for f in campus_dir.rglob("*")
                   if f.suffix.lower() in {".heic", ".heif", ".webp", ".dng"}]
    if unsupported:
        print(f"   ⚠️  {len(unsupported)} file(s) in an unsupported format (e.g. {unsupported[0].name}).")
        print("      Convert them to .jpg first — see data/README.md (iPhone: Settings > Camera >")
        print("      Formats > Most Compatible).")
    campus = T.list_images(campus_dir, T.CLASSES, source="campus") if campus_dir.is_dir() else []

    if not campus:
        print("   ℹ️  No campus photos found — training on PlantVillage only.")
        train_items, val_items = pv_train, pv_val
    else:
        counts = {c: 0 for c in T.CLASSES}
        for _, idx, _ in campus:
            counts[T.CLASSES[idx]] += 1
        for name, n in counts.items():
            flag = "  ⚠️ few photos" if 0 < n < MIN_PHOTOS_WARNING else ""
            print(f"   {name:32s} {n:4d} photos{flag}")

        # 3. Split campus photos (per class) and 4. oversample the training part
        c_train, c_val = T.stratified_split(campus, CAMPUS_VAL_SPLIT)
        train_items = pv_train + c_train * own.campus_repeat
        val_items = pv_val + c_val
        print(f"   → {len(c_train)} campus photos for training (×{own.campus_repeat} = "
              f"{len(c_train) * own.campus_repeat}), {len(c_val)} held out for validation")

    # 5. Train + quantize + export
    T.run_pipeline(train_items, val_items, model_type=args.model_type,
                   epochs=args.epochs, finetune_epochs=args.finetune_epochs)


if __name__ == "__main__":
    main()

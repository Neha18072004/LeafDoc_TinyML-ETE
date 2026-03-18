"""
Crop Disease Classifier — MobileNetV2 Transfer Learning
This script is intended to be run in a Google Colab notebook with a T4 GPU enabled,
not on a local machine, due to the heavy computational requirements of CNN training.

Dataset: https://www.kaggle.com/datasets/vipoooool/new-plant-diseases-dataset
Run this in Google Colab with GPU enabled (Runtime > Change runtime type > GPU)
"""

import tensorflow as tf
from tensorflow.keras.applications import MobileNetV2
from tensorflow.keras.layers import Dense, GlobalAveragePooling2D, Dropout
from tensorflow.keras.models import Model
from tensorflow.keras.preprocessing.image import ImageDataGenerator
from tensorflow.keras.callbacks import ModelCheckpoint, EarlyStopping, ReduceLROnPlateau
import matplotlib.pyplot as plt
import json
import os

# ─── CONFIG ───────────────────────────────────────────────────────────────────
# Directory paths assuming the Kaggle dataset zip was extracted in Colab
TRAIN_DIR = "new plant diseases dataset(augmented)/New Plant Diseases Dataset(Augmented)/train"
VALID_DIR = "new plant diseases dataset(augmented)/New Plant Diseases Dataset(Augmented)/valid"

# MobileNetV2 requires 224x224 input images
IMG_SIZE = (224, 224)

# Number of images processed before the model updates weights
BATCH_SIZE = 32

# Total number of times the entire dataset is passed forward and backward through the neural network
EPOCHS = 10

# Output filename for the trained Keras model weights
MODEL_SAVE_PATH = "plant_disease_model.h5"

# ─── DATA GENERATORS ──────────────────────────────────────────────────────────
# ImageDataGenerators create batches of tensor image data with real-time data augmentation.
# This prevents overfitting and helps the model generalize to new, unseen leaf photos.

# Training generator applies dynamic augmentation (rotation, shifting, shearing, flipping)
# so the network never sees the exact same image twice across epochs.
train_datagen = ImageDataGenerator(
    rescale=1.0 / 255,          # Normalize RGB array from 0-255 to 0.0-1.0
    rotation_range=20,          # Randomly rotate images up to 20 degrees
    width_shift_range=0.2,      # Randomly translate images horizontally
    height_shift_range=0.2,     # Randomly translate images vertically
    shear_range=0.2,            # Randomly shear images
    zoom_range=0.2,             # Randomly zoom inside pictures
    horizontal_flip=True,       # Randomly flip half of the images horizontally
    fill_mode="nearest",        # Fill empty pixels created by rotation/shifting
)

# Validation data is only rescaled to match training input, NO augmentation
valid_datagen = ImageDataGenerator(rescale=1.0 / 255)

# Load training data directly from the folder structure (each subfolder is a class)
train_generator = train_datagen.flow_from_directory(
    TRAIN_DIR,
    target_size=IMG_SIZE,
    batch_size=BATCH_SIZE,
    class_mode="categorical",   # Multiclass classification uses one-hot encoded labels
)

# Load validation data
valid_generator = valid_datagen.flow_from_directory(
    VALID_DIR,
    target_size=IMG_SIZE,
    batch_size=BATCH_SIZE,
    class_mode="categorical",
)

# Automatically infer the number of disease classes from the subfolder count (should be 38)
NUM_CLASSES = len(train_generator.class_indices)
print(f"✅ Found {NUM_CLASSES} classes")

# ─── SAVE LABELS ──────────────────────────────────────────────────────────────
# Save the class mapping to a JSON file. This is CRITICAL.
# The FastAPI backend must load this exact file to convert the model's numerical
# output array back into human-readable disease strings.
class_labels = {v: k for k, v in train_generator.class_indices.items()}
with open("class_labels.json", "w") as f:
    json.dump(class_labels, f)
print("✅ Saved class_labels.json")

# ─── BUILD MODEL ──────────────────────────────────────────────────────────────
# We use Transfer Learning with MobileNetV2 as the base feature extractor.
# MobileNetV2 provides excellent accuracy while remaining lightweight enough for web APIs.

base_model = MobileNetV2(
    input_shape=(224, 224, 3),
    include_top=False,            # Only keep the convolution layers, drop the ImageNet classifier
    weights="imagenet",           # Load weights pre-trained on the 1.2M ImageNet dataset
)
base_model.trainable = False      # Freeze base layer weights so they don't break during initial training

# Attach custom classification head matching our 38 classes
x = base_model.output
x = GlobalAveragePooling2D()(x)   # Compress spatial dimensions to a 1D vector
x = Dense(256, activation="relu")(x) # Hidden layer to learn dataset-specific connections
x = Dropout(0.4)(x)               # Randomly ignore 40% of neurons to prevent overfitting
output = Dense(NUM_CLASSES, activation="softmax")(x) # Output layer: probabilities for each class

model = Model(inputs=base_model.input, outputs=output)

model.compile(
    optimizer=tf.keras.optimizers.Adam(learning_rate=1e-3),
    loss="categorical_crossentropy",
    metrics=["accuracy"],
)

model.summary()

# ─── CALLBACKS ────────────────────────────────────────────────────────────────
# Tools that execute during training at the end of every epoch.
callbacks = [
    # Auto-saves the model, but only if validation accuracy improves
    ModelCheckpoint(MODEL_SAVE_PATH, save_best_only=True, monitor="val_accuracy", verbose=1),
    # Stops training early if the model stops improving for 3 straight epochs, preventing overfitting
    EarlyStopping(patience=3, restore_best_weights=True, verbose=1),
    # Drops the learning rate by 80% if progress plateaus for 2 epochs
    ReduceLROnPlateau(factor=0.2, patience=2, verbose=1),
]

# ─── TRAIN (PHASE 1) ──────────────────────────────────────────────────────────
# Train only the new custom Dense layers. The frozen MobileNetV2 base extracts features.
print("\n🚀 Starting training...")
history = model.fit(
    train_generator,
    validation_data=valid_generator,
    epochs=EPOCHS,
    callbacks=callbacks,
)

# ─── FINE-TUNE (PHASE 2) ──────────────────────────────────────────────────────
# Unfreeze the very top layers of the MobileNetV2 base to gently adapt its
# generic ImageNet features to specifically recognize leaf textures and lesions.
print("\n🔧 Fine-tuning top layers...")
base_model.trainable = True
for layer in base_model.layers[:-30]:  # Keep the deepest layer frozen, unlock the final 30
    layer.trainable = False

# Recompile model with a much lower learning rate so we don't destroy the pre-trained weights
model.compile(
    optimizer=tf.keras.optimizers.Adam(learning_rate=1e-5),
    loss="categorical_crossentropy",
    metrics=["accuracy"],
)

history_ft = model.fit(
    train_generator,
    validation_data=valid_generator,
    epochs=5,
    callbacks=callbacks,
)

# ─── PLOT RESULTS ─────────────────────────────────────────────────────────────
# Generate a static subplot showing how accuracy rose and loss dropped over time.
plt.figure(figsize=(12, 4))
plt.subplot(1, 2, 1)
plt.plot(history.history["accuracy"], label="Train Acc")
plt.plot(history.history["val_accuracy"], label="Val Acc")
plt.title("Accuracy")
plt.legend()

plt.subplot(1, 2, 2)
plt.plot(history.history["loss"], label="Train Loss")
plt.plot(history.history["val_loss"], label="Val Loss")
plt.title("Loss")
plt.legend()

plt.savefig("training_plot.png")
plt.show()

print(f"\n✅ Model saved to {MODEL_SAVE_PATH}")
print("✅ Training complete!")

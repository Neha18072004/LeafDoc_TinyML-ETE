"""
FastAPI Backend — Crop Disease Classifier
This is the main REST API server that receives leaf images from the React frontend,
runs them through the pre-trained MobileNetV2 disease classification model, and
returns structured JSON predictions.

Run: uvicorn backend:app --reload --port 8000
Requirements: pip install fastapi uvicorn tensorflow pillow python-multipart
"""

from fastapi import FastAPI, File, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
import tensorflow as tf
import numpy as np
from PIL import Image
import io
import json

app = FastAPI(title="Crop Disease Classifier API")

# ─── CORS (allow React frontend) ──────────────────────────────────────────────
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000", "http://localhost:3001", "http://localhost:5173"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# ─── LOAD MODEL & LABELS ──────────────────────────────────────────────────────
# The .h5 model file contains the complete Keras architecture and trained weights.
# It is loaded once into memory when the server starts.
print("Loading model...")
model = tf.keras.models.load_model("plant_disease_model.h5")

# The class labels dictionary maps the model's numerical output index (0-37)
# to a human-readable disease string (e.g., "Apple___Apple_scab")
with open("class_labels.json", "r") as f:
    class_labels = json.load(f)  # { "0": "Apple___Apple_scab", ... }

print(f"✅ Model loaded. {len(class_labels)} classes.")

IMG_SIZE = (224, 224)

# ─── HELPER: Parse class label into plant + condition ─────────────────────────
def parse_label(raw_label: str):
    """
    Parses the raw dataset string format into independent plant and condition components.
    Input format expected: "PlantName___Disease_Condition_Name"
    Converts 'Apple___Apple_scab' → { plant: 'Apple', condition: 'Apple Scab', is_healthy: False }
    """
    parts = raw_label.split("___")
    plant = parts[0].replace("_", " ")
    condition = parts[1].replace("_", " ") if len(parts) > 1 else "Unknown"
    is_healthy = "healthy" in condition.lower()
    return {
        "plant": plant,
        "condition": condition,
        "is_healthy": is_healthy,
    }

# ─── ROUTES ───────────────────────────────────────────────────────────────────

# GET /
# Simple health check endpoint to verify the API is online.
@app.get("/")
def root():
    return {"message": "Crop Disease Classifier API is running 🌿"}


# GET /classes
# Returns the complete dictionary mapping of all 38 possible disease categories.
@app.get("/classes")
def get_classes():
    return {"total": len(class_labels), "classes": class_labels}


# ─── PREDICT ENDPOINT ─────────────────────────────────────────────────────────
# POST /predict
# Accepts: multipart/form-data with a single image file field named "file"
# Returns: JSON object containing the top prediction {"prediction"} and top-5 array {"top5"}
# Flow: read image bytes → convert RGB → resize 224x224 → normalize [0,1] → model.predict → sort → return JSON
@app.post("/predict")
async def predict(file: UploadFile = File(...)):
    # Validate file type
    if file.content_type not in ["image/jpeg", "image/png", "image/jpg", "image/webp"]:
        return JSONResponse(
            status_code=400,
            content={"error": "Only JPEG/PNG images are supported."},
        )

    # Read and preprocess image
    contents = await file.read()
    image = Image.open(io.BytesIO(contents)).convert("RGB")
    image = image.resize(IMG_SIZE)
    img_array = np.array(image) / 255.0
    img_array = np.expand_dims(img_array, axis=0)  # shape: (1, 224, 224, 3)

    # Predict
    predictions = model.predict(img_array)[0]  # shape: (NUM_CLASSES,)
    top5_indices = np.argsort(predictions)[::-1][:5]

    top5 = []
    for idx in top5_indices:
        raw_label = class_labels[str(idx)]
        parsed = parse_label(raw_label)
        top5.append({
            "rank": len(top5) + 1,
            "raw_label": raw_label,
            "plant": parsed["plant"],
            "condition": parsed["condition"],
            "is_healthy": parsed["is_healthy"],
            "confidence": round(float(predictions[idx]) * 100, 2),
        })

    best = top5[0]

    return {
        "prediction": {
            "plant": best["plant"],
            "condition": best["condition"],
            "is_healthy": best["is_healthy"],
            "confidence": best["confidence"],
        },
        "top5": top5,
        "status": "healthy" if best["is_healthy"] else "diseased",
    }


import cv2
import base64

# ─── GRAD-CAM ENDPOINT ────────────────────────────────────────────────────────
# POST /gradcam
# Accepts: multipart/form-data with a single image file field named "file"
# Returns: JSON object containing a base64 encoded heatmap overlay image
# Flow: forward pass → compute gradients of top class w.r.t last conv layer → pool → overlay on original image
@app.post("/gradcam")
async def gradcam(file: UploadFile = File(...)):
    if file.content_type not in ["image/jpeg", "image/png", "image/jpg", "image/webp"]:
        return JSONResponse(status_code=400, content={"error": "Only JPEG/PNG images are supported."})

    contents = await file.read()
    orig_img = Image.open(io.BytesIO(contents)).convert("RGB")
    image = orig_img.resize(IMG_SIZE)
    img_array = np.array(image) / 255.0
    img_array = np.expand_dims(img_array, axis=0)

    # 1. Forward pass
    predictions = model.predict(img_array)
    pred_index = np.argmax(predictions[0])

    # 2. Grad-CAM setup
    # The last layer with 4D output in MobileNetV2 is typically 'out_relu'
    last_conv_layer_name = "out_relu"
    try:
        last_conv_layer = model.get_layer(last_conv_layer_name)
    except ValueError:
        # Fallback to finding the last conv layer dynamically
        for layer in reversed(model.layers):
            if hasattr(layer, "output") and layer.output is not None and len(layer.output.shape) == 4:
                last_conv_layer = layer
                break

    grad_model = tf.keras.models.Model(
        [model.inputs], [last_conv_layer.output, model.output]
    )

    # 3. Compute gradients
    with tf.GradientTape() as tape:
        last_conv_layer_output, preds = grad_model(img_array)
        class_channel = preds[:, pred_index]

    grads = tape.gradient(class_channel, last_conv_layer_output)
    
    # 4. Pool gradients and compute heatmap
    pooled_grads = tf.reduce_mean(grads, axis=(0, 1, 2))
    last_conv_layer_output = last_conv_layer_output[0]
    heatmap = last_conv_layer_output @ pooled_grads[..., tf.newaxis]
    heatmap = tf.squeeze(heatmap)

    # 5. Normalize heatmap
    heatmap = tf.maximum(heatmap, 0) / tf.math.reduce_max(heatmap)
    heatmap = heatmap.numpy()

    # 6. Overlay on original image
    heatmap = cv2.resize(heatmap, (orig_img.width, orig_img.height))
    heatmap = np.uint8(255 * heatmap)
    heatmap = cv2.applyColorMap(heatmap, cv2.COLORMAP_JET)

    # Convert RGB to BGR for OpenCV
    orig_img_cv = np.array(orig_img)[:, :, ::-1].copy()
    
    # Superimpose
    superimposed_img = cv2.addWeighted(heatmap, 0.5, orig_img_cv, 0.5, 0)
    
    # Convert back to RGB
    superimposed_img = superimposed_img[:, :, ::-1]
    
    # 7. Encode to base64
    success, encoded_image = cv2.imencode('.png', superimposed_img[:, :, ::-1])
    if not success:
        return JSONResponse(status_code=500, content={"error": "Failed to encode image"})
        
    b64_string = base64.b64encode(encoded_image).decode('utf-8')
    
    return {"heatmap": f"data:image/png;base64,{b64_string}"}


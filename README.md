# 🌿 LeafScan — Crop Disease Detection System

> A deep learning-powered web application that classifies plant leaf diseases from images using a MobileNetV2 CNN, served via a FastAPI backend and a React frontend.

---

## Problem Statement

Crop diseases are responsible for yield losses of 20–40% globally. Farmers, especially in developing regions, lack access to agricultural experts for timely diagnosis. LeafScan addresses this by enabling anyone with a smartphone or computer to photograph a leaf and receive an instant, AI-powered disease diagnosis — along with treatment recommendations — without requiring internet connectivity beyond a local server.

---

## What This Project Does

LeafScan takes a leaf image as input and:
1. Classifies it into one of 38 disease categories spanning 14 crop species
2. Returns the top 5 most likely diagnoses with confidence scores
3. Displays disease information — what it is, how it spreads, and which crops it affects
4. Provides treatment recommendations specific to the detected disease
5. Generates a downloadable PDF diagnosis report
6. Maintains a scan history with export to CSV
7. Displays an AI Focus Map showing which regions of the leaf the model attended to

---

## Project Flow
```
User uploads leaf image (drag & drop or camera)
        ↓
React frontend sends image to FastAPI backend via POST /predict
        ↓
Backend preprocesses image: resize to 224×224, normalize to [0,1]
        ↓
MobileNetV2 model runs inference → outputs probability vector of 38 classes
        ↓
Backend parses top-5 predictions, formats response as JSON
        ↓
React frontend displays: status, diagnosis, confidence, top-5, disease info, treatment
        ↓
User can download PDF report or export scan history as CSV
```

---

## Dataset Details

| Property | Details |
|---|---|
| Name | New Plant Diseases Dataset |
| Source | Kaggle — vipoooool |
| Link | https://www.kaggle.com/datasets/vipoooool/new-plant-diseases-dataset |
| Total Images | 87,000+ leaf images |
| Classes | 38 (14 crop species × healthy + disease variants) |
| Format | Pre-split into `train/` and `valid/` folders |
| Image Size | Variable — resized to 224×224 during training |
| Augmentation | Rotation, horizontal flip, zoom, width/height shift |

The dataset is based on the original PlantVillage dataset published by Hughes & Salathé (2015) — an open-access repository of 54,306 labelled leaf images. The Kaggle version used here extends this with additional augmentation, bringing the total to 87,000+ images.

---

## Model Architecture

The model uses **Transfer Learning** with MobileNetV2 as the base feature extractor.

### Why MobileNetV2?
MobileNetV2 uses Depthwise Separable Convolutions which are ~9x computationally cheaper than standard convolutions while maintaining high accuracy. It was pre-trained on ImageNet (1.2 million images, 1000 classes), giving it strong general visual features that transfer well to plant disease classification.

### Architecture Stack
```
Input (224 × 224 × 3)
        ↓
MobileNetV2 Base — 16 Inverted Residual Blocks
  Each block: Expand (1×1 conv) → Depthwise (3×3 conv) → Project (1×1 conv)
  Skip connection added when input shape = output shape
  Frozen during training (2,257,984 non-trainable params)
        ↓
GlobalAveragePooling2D — 7×7×1280 → 1280 (0 params)
        ↓
Dense (256, ReLU) — 327,936 trainable params
        ↓
Dropout (0.4) — 40% neurons dropped during training
        ↓
Dense (38, Softmax) — 9,766 trainable params
        ↓
Output: probability distribution over 38 disease classes
```

### Parameter Summary

| Layer | Parameters | Trainable |
|---|---|---|
| MobileNetV2 Base | 2,257,984 | No (Frozen) |
| Dense (256) | 327,936 | Yes |
| Dropout (0.4) | 0 | — |
| Dense (38) | 9,766 | Yes |
| **Total** | **2,595,686** | **337,702** |

---

## How the Model Was Trained (Google Colab)

The model was **not trained locally**. Training was performed in Google Colab using a free T4 GPU because the dataset (1.2GB) and model training would be too slow on a CPU.

### Training Steps:
1. Open `train_model.py` in Google Colab
2. Set Runtime → Change runtime type → T4 GPU
3. Download the dataset using the Kaggle API:
```python
   !pip install kaggle
   # Upload kaggle.json API key
   !kaggle datasets download -d vipoooool/new-plant-diseases-dataset
   !unzip new-plant-diseases-dataset.zip
```
4. Run `train_model.py` — training takes approximately 15–20 minutes
5. After training, two files are generated:
   - `plant_disease_model.h5` — the trained Keras model weights
   - `class_labels.json` — mapping of class index → disease label
6. Download both files from Colab and place them in the `backend/` folder

### Why `.h5` format?
The `.h5` (HDF5) format saves the entire Keras model including architecture, weights, and optimizer state. This allows the FastAPI backend to load the model instantly at startup without needing to retrain.

---

## Technology Stack

| Layer | Technology | Purpose |
|---|---|---|
| Model Training | TensorFlow / Keras | Build and train the CNN |
| Base Model | MobileNetV2 (ImageNet) | Transfer learning feature extractor |
| Backend | FastAPI (Python) | REST API serving predictions |
| Model Serving | TensorFlow + Pillow | Load `.h5` model and preprocess images |
| Frontend | React + Vite | User interface |
| Styling | CSS (custom) | Component styling |
| PDF Generation | jsPDF (CDN) | Generate downloadable diagnosis reports |
| HTTP | Fetch API | Frontend → Backend communication |
| History | localStorage | Persist scan history across sessions |

---

## How the Backend Connects to the Frontend
```
React Frontend (localhost:3000)
        |
        | POST /predict
        | Content-Type: multipart/form-data
        | Body: { file: <image file> }
        |
        ↓
FastAPI Backend (localhost:8000)
        |
        | 1. Reads uploaded image bytes
        | 2. Opens with Pillow, converts to RGB
        | 3. Resizes to 224×224
        | 4. Normalizes pixel values to [0,1]
        | 5. Runs model.predict()
        | 6. Sorts predictions, takes top 5
        | 7. Parses "Plant___Condition" labels
        |
        ↓
JSON Response:
{
  "prediction": {
    "plant": "Tomato",
    "condition": "Early blight",
    "confidence": 91.24,
    "is_healthy": false
  },
  "top5": [ { rank, plant, condition, confidence, is_healthy }, ... ],
  "status": "diseased"
}
        |
        ↓
React displays result cards, disease info, treatment, confidence explainer
```

CORS is enabled in `backend.py` to allow requests from `localhost:3000` and `localhost:5173`.

---

## Prediction Logic

1. The uploaded image is sent as `multipart/form-data` to `POST /predict`
2. The backend reads the file bytes, opens with Pillow, converts to RGB
3. Resizes to 224×224 pixels (MobileNetV2's required input size)
4. Normalizes: divides all pixel values by 255.0 → range [0, 1]
5. Expands dims to shape (1, 224, 224, 3) for batch processing
6. Runs `model.predict()` → output shape (1, 38)
7. Takes `argmax` of top-5 indices using `np.argsort(predictions)[::-1][:5]`
8. Maps each index to its label using `class_labels.json`
9. Parses the label string "Tomato___Early_blight" → plant: "Tomato", condition: "Early Blight"
10. Returns structured JSON

---

## Treatment Logic

Treatment recommendations are hardcoded in the frontend (`App.jsx`) as a lookup dictionary keyed by disease condition name. The frontend matches the predicted condition string against the dictionary keys using a partial string match:
```js
const key = Object.keys(DISEASE_INFO).find(k =>
  condition?.toLowerCase().includes(k.toLowerCase())
);
```

If no match is found, a default generic recommendation is shown. This approach keeps treatment data entirely on the frontend — no additional API call needed.

---

## Implementation Instructions

### Prerequisites
- Python 3.8+
- Node.js 18+
- `plant_disease_model.h5` and `class_labels.json` in the `backend/` folder (generated from Colab training)

### Step 1 — Start the Backend
```bash
cd backend
pip install -r requirements.txt
uvicorn backend:app --reload --port 8000
```
Verify at: http://localhost:8000

### Step 2 — Start the Frontend
```bash
cd frontend
npm install
npm run dev
```
Open: http://localhost:3000

### Step 3 — Use the App
1. The splash screen plays on load
2. Upload a leaf image or use Live Scan (camera)
3. Click Analyze Leaf
4. View diagnosis, confidence, disease info, and treatment
5. Download PDF report or export history as CSV

---

## API Endpoints

| Method | Endpoint | Description |
|---|---|---|
| GET | `/` | Health check — confirms server is running |
| GET | `/classes` | Returns all 38 class labels |
| POST | `/predict` | Accepts image, returns disease prediction |

---

## Project Structure
```
leafscan/
├── train_model.py              # Model training script — run in Google Colab
├── README.md                   # This file
├── backend/
│   ├── backend.py              # FastAPI server
│   ├── requirements.txt        # Python dependencies
│   ├── plant_disease_model.h5  # Trained model (generated by Colab)
│   └── class_labels.json       # Class index → label map (generated by Colab)
└── frontend/
    ├── index.html              # Vite HTML entry point
    ├── package.json            # npm config
    ├── vite.config.js          # Vite config
    └── src/
        ├── main.jsx            # React entry point + splash screen logic
        ├── App.jsx             # Main application component
        ├── App.css             # Application styles
        ├── SplashScreen.jsx    # Animated splash screen component
        └── SplashScreen.css    # Splash screen styles
```

---

## Results

| Metric | Value |
|---|---|
| Validation Accuracy | 92.73% |
| Training Epochs | 3 |
| Training Time | ~20 minutes (Colab T4 GPU) |
| Model Size | 9.90 MB |
| Inference Time | < 1 second per image |
| Classes | 38 |
| Trainable Parameters | 337,702 |

---

## Acknowledgements

- PlantVillage Dataset — Hughes & Salathé (2015)
- MobileNetV2 — Sandler et al. (2018), Google
- TensorFlow / Keras — Google
- FastAPI — Sebastián Ramírez

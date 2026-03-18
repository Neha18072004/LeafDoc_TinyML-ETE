// ─── APP COMPONENT ────────────────────────────────────────────────────────────
// Main application component for LeafScan.
// Handles image upload from file or camera, coordinates the API prediction flow,
// manages the display of disease diagnosis and treatments, stores scan history in localStorage,
// and manages the generation of downloadable PDF/Txt reports and CSV exports.
// ─────────────────────────────────────────────────────────────────────────────

import { useState, useRef, useCallback, useEffect } from "react";
import "./App.css";

// Base URL for the FastAPI backend serving the MobileNetV2 disease classification model
const API_URL = "http://localhost:8000";

// Determines the appropriate text, icon, and CSS color tone for the confidence explainer block
// based on the raw prediction confidence percentage and whether the diagnosis is "healthy" or "diseased".
function getConfidenceExplainer(confidence, isHealthy) {
  if (confidence >= 80) {
    return {
      icon: "✓",
      text: isHealthy
        ? "The model is highly confident this plant is healthy. No further action needed."
        : "The model is highly confident disease is present. Immediate treatment is recommended.",
      tone: "high",
    };
  } else if (confidence >= 60) {
    return {
      icon: "◎",
      text: "The model is reasonably confident in this diagnosis. Consider retaking the photo in better lighting to confirm.",
      tone: "mid",
    };
  } else if (confidence >= 40) {
    return {
      icon: "⚠",
      text: "Moderate uncertainty detected. Try a closer, well-lit photo of a single leaf on a plain background for a stronger result.",
      tone: "low",
    };
  } else {
    return {
      icon: "✕",
      text: "The model is uncertain about this diagnosis. The image may be unclear, too dark, or not a leaf. Please retake the photo.",
      tone: "verylow",
    };
  }
}

/* ═══════════════════════════════════════════════════════════════════════════ */
/*  DISEASE INFO LOOKUP                                                       */
/* ═══════════════════════════════════════════════════════════════════════════ */
const DISEASE_INFO = {
  "Early_blight": {
    what: "A fungal disease caused by Alternaria solani producing dark concentric lesions on older leaves.",
    spread: "Spreads through infected plant debris, contaminated soil, and water splash.",
    crops: "Tomatoes, potatoes.",
    treatment: "Apply chlorothalonil or mancozeb fungicide. Remove infected leaves promptly. Avoid overhead watering."
  },
  "Late_blight": {
    what: "A water mold disease caused by Phytophthora infestans. Responsible for the 1840s Irish Potato Famine.",
    spread: "Spreads rapidly in cool wet conditions through airborne sporangia.",
    crops: "Tomatoes, potatoes.",
    treatment: "Apply copper-based fungicide. Improve air circulation. Destroy infected plants."
  },
  "Bacterial_spot": {
    what: "A bacterial infection by Xanthomonas species causing dark water-soaked lesions on leaves and fruit.",
    spread: "Spreads through rain splash, contaminated seeds, and warm humid conditions.",
    crops: "Tomatoes, peppers, peaches, plums.",
    treatment: "Apply copper-based bactericide. Remove infected plant parts. Avoid working with wet plants."
  },
  "Apple_scab": {
    what: "A fungal disease caused by Venturia inaequalis creating dark, scabby lesions on leaves and fruit.",
    spread: "Wind-borne ascospores released from fallen infected leaves in spring.",
    crops: "Apples, pears, crabapples.",
    treatment: "Apply fungicide at petal fall. Prune for air circulation. Clean up fallen leaves."
  },
  "Black_rot": {
    what: "A fungal disease caused by Guignardia bidwellii producing dark expanding lesions and fruit mummification.",
    spread: "Rain splash from overwintering mummified fruit and infected canes.",
    crops: "Grapes, cabbage, cruciferous vegetables.",
    treatment: "Apply copper-based fungicide. Prune infected areas. Improve drainage."
  },
  "Cedar_apple_rust": {
    what: "A fungal disease caused by Gymnosporangium juniperi-virginianae creating bright orange spots on apple leaves.",
    spread: "Requires two host plants (apple and juniper/cedar). Spores travel via wind.",
    crops: "Apples, crabapples, junipers, eastern red cedar.",
    treatment: "Apply myclobutanil fungicide. Remove nearby juniper plants."
  },
  "Powdery_mildew": {
    what: "A fungal disease creating a white powdery coating on leaf surfaces that inhibits photosynthesis.",
    spread: "Airborne spores. Thrives in warm days, cool nights, and moderate humidity.",
    crops: "Cucurbits, grapes, roses, cereals.",
    treatment: "Apply potassium bicarbonate or neem oil. Improve air circulation."
  },
  "Septoria_leaf_spot": {
    what: "A fungal disease caused by Septoria lycopersici creating small circular spots with dark borders.",
    spread: "Rain splash from infected soil and debris. Favored by warm, wet conditions.",
    crops: "Tomatoes, occasionally other solanaceous crops.",
    treatment: "Apply copper or sulfur fungicide. Mulch around base. Remove lower infected leaves."
  },
  "Leaf_Mold": {
    what: "A fungal disease caused by Passalora fulva creating yellowish spots on upper leaf surfaces.",
    spread: "Airborne spores in high humidity greenhouse environments.",
    crops: "Tomatoes (primarily greenhouse-grown).",
    treatment: "Improve ventilation. Apply copper fungicide. Reduce humidity."
  },
  "Target_Spot": {
    what: "A fungal disease caused by Corynespora cassiicola creating concentric ring lesions on leaves.",
    spread: "Rain splash and wind. Thrives in warm, humid conditions.",
    crops: "Tomatoes, soybeans, cotton, cucumbers.",
    treatment: "Apply chlorothalonil or mancozeb. Remove affected leaves."
  },
  "Common_rust": {
    what: "A fungal disease caused by Puccinia sorghi creating raised reddish-brown pustules on both leaf surfaces.",
    spread: "Spores travel long distances via wind. Favored by cool, moist conditions.",
    crops: "Corn (maize), sweet corn.",
    treatment: "Apply sulfur fungicide early. Remove infected debris after season."
  },
  "Northern_Leaf_Blight": {
    what: "A fungal disease caused by Exserohilum turcicum producing long elliptical grayish-green lesions.",
    spread: "Wind-borne spores from infected crop residue.",
    crops: "Corn (maize), sorghum.",
    treatment: "Use resistant hybrids. Apply foliar fungicides. Rotate crops."
  },
  "Haunglongbing": {
    what: "Also known as citrus greening — a devastating bacterial disease that is incurable once established.",
    spread: "Transmitted by the Asian citrus psyllid insect. Can also spread through grafting.",
    crops: "All citrus species (oranges, lemons, limes, grapefruit).",
    treatment: "Remove infected trees. Control psyllid vectors with insecticide."
  },
  "Leaf_scorch": {
    what: "A condition causing browning and death of leaf margins due to environmental stress or bacterial infection.",
    spread: "Environmental stress (drought, wind) or bacterial Xylella fastidiosa via leafhoppers.",
    crops: "Strawberries, shade trees, many ornamentals.",
    treatment: "Ensure adequate watering. Mulch roots. Provide partial shade if possible."
  },
  "Spider_mites": {
    what: "Tiny arachnid pests that feed on plant cell contents causing stippled, yellowed leaves.",
    spread: "Wind, contaminated plants, and tools. Thrive in hot, dry conditions.",
    crops: "Tomatoes, beans, strawberries, many ornamentals.",
    treatment: "Apply neem oil or insecticidal soap. Increase humidity around plants."
  },
  "Tomato_mosaic_virus": {
    what: "A viral disease causing mottled light and dark green patterns on leaves with distortion.",
    spread: "Transmitted mechanically through tools, hands, and contaminated seeds.",
    crops: "Tomatoes, peppers, many solanaceous crops.",
    treatment: "Remove infected plants. Disinfect tools. Use resistant varieties."
  },
  "Tomato_Yellow_Leaf_Curl_Virus": {
    what: "A viral disease (TYLCV) causing severe leaf curling, yellowing, and stunted growth.",
    spread: "Transmitted by whiteflies (Bemisia tabaci). Once infected, plants cannot be cured.",
    crops: "Tomatoes, peppers, beans.",
    treatment: "Control whiteflies with insecticidal soap. Remove infected plants."
  },
  "Esca": {
    what: "A complex fungal wood disease of grapevines also known as Black Measles.",
    spread: "Enters through pruning wounds. Fungi colonize the wood over multiple years.",
    crops: "Grapes.",
    treatment: "No chemical cure. Prune affected areas. Maintain vine health."
  },
  "Cercospora_leaf_spot": {
    what: "A fungal disease causing small greyish spots with darker borders on leaves.",
    spread: "Wind and water splash. Thrives in warm humid environments.",
    crops: "Corn, beets, many vegetables.",
    treatment: "Apply fungicide containing azoxystrobin. Rotate crops. Remove debris."
  },
  "healthy": {
    what: "No disease detected. The plant appears to be in good health.",
    spread: "N/A",
    crops: "N/A",
    treatment: "Continue regular monitoring and good agricultural practices."
  },
  "default": {
    what: "A condition affecting the plant caused by fungal, bacterial or viral pathogens.",
    spread: "Can spread through water, air, contaminated soil or infected plant material.",
    crops: "Various crops depending on the specific pathogen.",
    treatment: "Consult a certified agronomist for the correct treatment plan."
  }
};

// Helper to look up human-readable disease information and treatment advice based on the raw model prediction string.
// Performs a loose string match to find the corresponding entry in DISEASE_INFO.
// Returns a default fallback object if the disease is unknown or not matched.
function findDiseaseInfo(condition) {
  if (!condition) return DISEASE_INFO["default"];
  const lower = condition.toLowerCase();
  if (lower.includes("healthy")) return DISEASE_INFO["healthy"];
  for (const key of Object.keys(DISEASE_INFO)) {
    if (key === "default" || key === "healthy") continue;
    if (lower.includes(key.toLowerCase()) || key.toLowerCase().includes(lower.replace(/ /g, "_"))) {
      return DISEASE_INFO[key];
    }
  }
  return DISEASE_INFO["default"];
}

/* ═══════════════════════════════════════════════════════════════════════════ */
/*  HELPERS                                                                    */
/* ═══════════════════════════════════════════════════════════════════════════ */
// Maps confidence tiers (0-100) to corresponding CSS variables for UI color coding (green/amber/red).
function getConfidenceColor(confidence) {
  if (confidence >= 80) return "var(--high)";
  if (confidence >= 50) return "var(--mid)";
  return "var(--low)";
}

// Converts the scan history array into a downloadable CSV file.
// Generates a Blob, creates an object URL, and triggers an invisible link click.
function exportCSV(history) {
  if (history.length === 0) return;
  const headers = ["Date", "Time", "Plant", "Condition", "Confidence", "Status"];
  const rows = history.map((r) => {
    const d = new Date(r.id);
    return [d.toLocaleDateString(), d.toLocaleTimeString(), `"${r.plant}"`, `"${r.condition}"`, `${r.confidence}%`, r.status].join(",");
  });
  const csv = [headers.join(","), ...rows].join("\n");
  const blob = new Blob([csv], { type: "text/csv;charset=utf-8;" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = `leafscan_history_${new Date().toISOString().slice(0, 10)}.csv`;
  link.click();
  URL.revokeObjectURL(url);
}

// Generates a downloadable plain text (.txt) diagnosis report from the prediction result.
// Creates a Blob of formatted text strings and triggers a download link click.
function exportResultTxt(result) {
  if (!result) return;
  const lines = [
    "LeafScan — Diagnosis Report",
    "═══════════════════════════",
    "",
    `Plant:       ${result.prediction.plant}`,
    `Condition:   ${result.prediction.condition}`,
    `Confidence:  ${result.prediction.confidence}%`,
    `Status:      ${result.status === "healthy" ? "Healthy" : "Diseased"}`,
    "",
    "Top 5 Predictions:",
    ...result.top5.map((t) => `  #${t.rank}  ${t.plant} — ${t.condition}  (${t.confidence}%)`),
    "",
    `Generated: ${new Date().toLocaleString()}`,
  ];
  const blob = new Blob([lines.join("\n")], { type: "text/plain" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = "leafscan_result.txt";
  link.click();
  URL.revokeObjectURL(url);
}

/* ═══════════════════════════════════════════════════════════════════════════ */
/*  INLINE COMPONENTS                                                          */
/* ═══════════════════════════════════════════════════════════════════════════ */

/* ── Severity Gauge ──────────────────────────────────────────────────────── */
function SeverityGauge({ confidence }) {
  const radius = 80;
  const cx = 120;
  const cy = 100;

  const startX = cx - radius;
  const startY = cy;
  const endX = cx + radius;
  const endY = cy;

  const angle = 180 - (confidence / 100) * 180;
  const rad = (angle * Math.PI) / 180;
  const fillX = cx + radius * Math.cos(rad);
  const fillY = cy - radius * Math.sin(rad);

  const largeArc = 0; // semicircle gauge: arc is always ≤ 180°

  const color =
    confidence >= 80 ? "#16a34a" :
    confidence >= 50 ? "#d97706" : "#dc2626";

  const label =
    confidence >= 80 ? "High" :
    confidence >= 50 ? "Moderate" : "Low";

  return (
    <div className="gauge-wrapper">
      <svg width="240" height="130" viewBox="0 0 240 130">
        <path
          d={`M ${startX} ${startY} A ${radius} ${radius} 0 0 1 ${endX} ${endY}`}
          fill="none" stroke="#e8f0e4" strokeWidth="14" strokeLinecap="round"
        />
        {confidence > 0 && (
          <path
            d={`M ${startX} ${startY} A ${radius} ${radius} 0 ${largeArc} 1 ${fillX} ${fillY}`}
            fill="none" stroke={color} strokeWidth="14" strokeLinecap="round"
            style={{ transition: "all 0.8s ease" }}
          />
        )}
        <text x={cx} y={cy - 10} textAnchor="middle" fontSize="24" fontWeight="700" fill={color} fontFamily="'DM Mono', monospace">
          {confidence}%
        </text>
        <text x={cx} y={cy + 13} textAnchor="middle" fontSize="14" fill="#4a6644" fontFamily="'Syne', sans-serif">
          {label} confidence
        </text>
        <text x="20" y={cy + 26} fontSize="12" fill="#4a6644" fontFamily="'DM Mono', monospace">Low</text>
        <text x={cx} y={cy + 26} textAnchor="middle" fontSize="12" fill="#4a6644" fontFamily="'DM Mono', monospace">Moderate</text>
        <text x="220" y={cy + 26} textAnchor="end" fontSize="12" fill="#4a6644" fontFamily="'DM Mono', monospace">High</text>
      </svg>
    </div>
  );
}

/* ── Grad-CAM Card (real backend) ────────────────────────────────────────── */
function GradCAMCard({ preview, imageFile }) {
  const [mode, setMode] = useState("split");
  const [heatmapSrc, setHeatmapSrc] = useState(null);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState(null);

  // Fetch Grad-CAM heatmap when the imageFile prop changes.
  // Performs a POST request to the backend /gradcam endpoint to generate the explainability visualization.
  useEffect(() => {
    if (!imageFile) return;
    let cancelled = false;
    setLoading(true);
    setError(null);
    setHeatmapSrc(null);

    const formData = new FormData();
    formData.append("file", imageFile);

    // Call FastAPI backend to generate Grad-CAM for the uploaded image
    fetch(`${API_URL}/gradcam`, { method: "POST", body: formData })
      .then((res) => {
        if (!res.ok) throw new Error("Grad-CAM generation failed");
        return res.json();
      })
      .then((data) => {
        if (!cancelled) setHeatmapSrc(data.heatmap);
      })
      .catch((err) => {
        if (!cancelled) setError(err.message);
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });

    // Cleanup: prevent state updates if component unmounts before fetch completes
    return () => { cancelled = true; };
  }, [imageFile]);

  return (
    <div className="card">
      <div className="section-label-row">
        <span className="section-label">05 — AI Focus Map</span>
        <div className="mode-toggle">
          <button className={`toggle-btn ${mode === "split" ? "active" : ""}`} onClick={() => setMode("split")}>Split</button>
          <button className={`toggle-btn ${mode === "overlay" ? "active" : ""}`} onClick={() => setMode("overlay")}>Overlay</button>
        </div>
      </div>

      <p className="gradcam-note">
        🔍 Red/orange areas highlight where the model concentrated its attention to make the diagnosis.
      </p>

      {loading && (
        <div className="gradcam-loading">
          <span className="spinner" /> Generating heatmap...
        </div>
      )}

      {error && (
        <div className="error-box" style={{ marginTop: 12 }}>
          <span>⚠</span> {error}
        </div>
      )}

      {heatmapSrc && (
        <div className={`gradcam-container ${mode}`}>
          {mode === "split" ? (
            <>
              <div className="gradcam-panel">
                <span className="gradcam-panel-label">Original</span>
                <img src={preview} alt="Original" className="gradcam-img" />
              </div>
              <div className="gradcam-panel">
                <span className="gradcam-panel-label">AI Focus</span>
                <img src={heatmapSrc} alt="Heatmap" className="gradcam-img" />
              </div>
            </>
          ) : (
            <div className="gradcam-panel full">
              <img src={heatmapSrc} alt="Heatmap overlay" className="gradcam-img" style={{ width: "100%", height: 280 }} />
            </div>
          )}
        </div>
      )}
    </div>
  );
}

/* ═══════════════════════════════════════════════════════════════════════════ */
/*  APP                                                                        */
/* ═══════════════════════════════════════════════════════════════════════════ */
function App() {
  // Tracks the current image File object selected by the user for upload or camera capture
  const [image, setImage] = useState(null);
  
  // Tracks the object URL of the uploaded image to display a frontend visual preview
  const [preview, setPreview] = useState(null);
  
  // Stores the full model prediction response object from the backend API
  const [result, setResult] = useState(null);
  
  // Tracks the loading state during the image analysis API call
  const [loading, setLoading] = useState(false);
  
  // Tracks user-facing error messages (network issues, bad file formats)
  const [error, setError] = useState(null);
  
  // Tracks the drag-and-drop state to style the dropzone visually during a file drag
  const [dragging, setDragging] = useState(false);
  
  // Toggles the active tab between "upload" (file picker) and "live" (camera stream)
  const [scanMode, setScanMode] = useState("upload");
  
  // Stores the user's historical scan records. Initialized by checking localStorage on mount.
  const [history, setHistory] = useState(() => {
    try { return JSON.parse(localStorage.getItem("leafscan_history")) || []; }
    catch { return []; }
  });

  const fileInputRef = useRef(null);
  const resultsRef = useRef(null);
  const videoRef = useRef(null);
  const streamRef = useRef(null);

  // Persist history: Updates localStorage whenever the history array state changes
  useEffect(() => {
    localStorage.setItem("leafscan_history", JSON.stringify(history));
  }, [history]);

  // Cleanup camera on unmount: Stops video tracks when component unmounts to free hardware
  useEffect(() => { return () => stopCamera(); }, []);

  /* ── Stats ─────────────────────────────────────────────────────────────── */
  const totalScanned = history.length;
  const diseasedCount = history.filter((h) => h.status === "diseased").length;
  const healthyCount = history.filter((h) => h.status === "healthy").length;
  const avgConf =
    history.length > 0
      ? (history.reduce((sum, h) => sum + h.confidence, 0) / history.length).toFixed(1)
      : "—";

  /* ── Camera ────────────────────────────────────────────────────────────── */
  
  // Requests device camera permissions and initializes the video stream for Live Scan mode
  const startCamera = async () => {
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: "environment", width: 640, height: 480 }
      });
      streamRef.current = stream;
      if (videoRef.current) videoRef.current.srcObject = stream;
    } catch (err) {
      setError("Camera access denied. Please allow camera permissions.");
    }
  };

  // Halts all active video tracks attached to the current user media stream
  const stopCamera = () => {
    if (streamRef.current) {
      streamRef.current.getTracks().forEach((t) => t.stop());
      streamRef.current = null;
    }
  };

  const captureFromCamera = () => {
    const video = videoRef.current;
    if (!video) return;
    const canvas = document.createElement("canvas");
    canvas.width = video.videoWidth;
    canvas.height = video.videoHeight;
    canvas.getContext("2d").drawImage(video, 0, 0);
    canvas.toBlob((blob) => {
      const file = new File([blob], "capture.jpg", { type: "image/jpeg" });
      handleFile(file);
      setScanMode("upload");
      stopCamera();
    }, "image/jpeg", 0.9);
  };

  const handleModeSwitch = (mode) => {
    setScanMode(mode);
    if (mode === "live") {
      setResult(null);
      setImage(null);
      setPreview(null);
      startCamera();
    } else {
      stopCamera();
    }
  };

  /* ── File handling ─────────────────────────────────────────────────────── */
  
  // Validates the uploaded file type, clears previous results, and sets the image and preview states
  const handleFile = (file) => {
    if (!file) return;
    if (!["image/jpeg", "image/png", "image/jpg", "image/webp"].includes(file.type)) {
      setError("Please upload a JPEG or PNG image.");
      return;
    }
    setError(null);
    setResult(null);
    setImage(file);
    setPreview(URL.createObjectURL(file));
  };

  // Handles drag-and-drop file drops on the dropzone
  const handleDrop = useCallback((e) => {
    e.preventDefault();
    setDragging(false);
    handleFile(e.dataTransfer.files[0]);
  }, []);

  const handleDragOver = (e) => { e.preventDefault(); setDragging(true); };
  const handleDragLeave = () => setDragging(false);

  /* ── Predict ───────────────────────────────────────────────────────────── */
  
  // Coordinates the main API prediction call
  // Submits the selected image file to the FastAPI backend, unwraps the prediction JSON,
  // updates the history log, and scrolls the page down to the results section.
  const handlePredict = async () => {
    if (!image) return;
    setLoading(true);
    setError(null);
    setResult(null);

    const formData = new FormData();
    formData.append("file", image);

    try {
      const res = await fetch(`${API_URL}/predict`, {
        method: "POST",
        body: formData,
      });
      if (!res.ok) {
        const err = await res.json();
        throw new Error(err.error || "Prediction failed");
      }
      const data = await res.json();
      setResult(data);

      setHistory((prev) => [
        {
          id: Date.now(),
          plant: data.prediction.plant,
          condition: data.prediction.condition,
          confidence: data.prediction.confidence,
          status: data.status,
          timestamp: new Date().toLocaleString(),
          preview: preview,
        },
        ...prev,
      ]);

      setTimeout(() => {
        resultsRef.current?.scrollIntoView({ behavior: "smooth", block: "start" });
      }, 100);
    } catch (err) {
      setError(err.message || "Could not connect to server. Make sure the backend is running.");
    } finally {
      setLoading(false);
    }
  };

  const handleReset = () => {
    setImage(null);
    setPreview(null);
    setResult(null);
    setError(null);
    if (fileInputRef.current) fileInputRef.current.value = "";
  };

  const clearHistory = () => {
    setHistory([]);
    localStorage.removeItem("leafscan_history");
  };

  const diseaseInfo = result ? findDiseaseInfo(result.prediction.condition) : null;

  /* ═══════════════════════════════════════════════════════════════════════ */
  /*  RENDER                                                                */
  /* ═══════════════════════════════════════════════════════════════════════ */
  return (
    <div className="app">
      {/* ── Header ─────────────────────────────────────────────────────── */}
      <header className="header">
        <div className="header-inner">
          <div className="logo">
            <span className="logo-icon">🌿</span>
            <div>
              <h1 className="logo-title">LeafScan</h1>
              <p className="logo-sub">Crop Disease Intelligence</p>
            </div>
          </div>
          <div className="header-badge">CNN · MobileNetV2 · 38 Classes</div>
        </div>
      </header>

      <main className="main">
        {/* ── Stats Bar ──────────────────────────────────────────────── */}
        <div className="card stats-card">
          <div className="stat-item">
            <span className="stat-value">{totalScanned}</span>
            <span className="stat-label">Total Scanned</span>
          </div>
          <div className="stat-divider" />
          <div className="stat-item">
            <span className="stat-value diseased-num">{diseasedCount}</span>
            <span className="stat-label">Diseased</span>
          </div>
          <div className="stat-divider" />
          <div className="stat-item">
            <span className="stat-value healthy-num">{healthyCount}</span>
            <span className="stat-label">Healthy</span>
          </div>
          <div className="stat-divider" />
          <div className="stat-item">
            <span className="stat-value">{avgConf}{avgConf !== "—" ? "%" : ""}</span>
            <span className="stat-label">Avg Confidence</span>
          </div>
        </div>

        {/* ── Upload / Live Scan Panel ───────────────────────────────── */}
        <div className="card">
          <div className="section-label">01 — Capture & Upload</div>

          <div className="mode-tabs">
            <button className={`mode-tab ${scanMode === "upload" ? "active" : ""}`} onClick={() => handleModeSwitch("upload")}>
              📁 Upload
            </button>
            <button className={`mode-tab ${scanMode === "live" ? "active" : ""}`} onClick={() => handleModeSwitch("live")}>
              📷 Live Scan
            </button>
          </div>

          {scanMode === "live" ? (
            <div className="live-container">
              <video ref={videoRef} autoPlay playsInline muted className="live-video" />
              <button className="capture-btn" onClick={captureFromCamera}>📸 Capture & Analyze</button>
              <p className="tip">Point camera at a leaf and tap capture</p>
            </div>
          ) : (
            <>
              <div
                className={`dropzone ${dragging ? "dragging" : ""} ${preview ? "has-image" : ""}`}
                onDrop={handleDrop}
                onDragOver={handleDragOver}
                onDragLeave={handleDragLeave}
                onClick={() => !preview && fileInputRef.current?.click()}
              >
                {preview ? (
                  <div className="preview-wrapper">
                    <img src={preview} alt="Leaf preview" className="preview-img" />
                    <button className="remove-btn" onClick={(e) => { e.stopPropagation(); handleReset(); }}>✕</button>
                  </div>
                ) : (
                  <div className="drop-content">
                    <div className="drop-icon">
                      <svg width="48" height="48" viewBox="0 0 48 48" fill="none">
                        <path d="M24 4C13 4 4 13 4 24s9 20 20 20 20-9 20-20S35 4 24 4z" stroke="currentColor" strokeWidth="1.5" fill="none" opacity="0.3" />
                        <path d="M24 14v14M17 21l7-7 7 7" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
                        <path d="M16 34h16" stroke="currentColor" strokeWidth="2" strokeLinecap="round" opacity="0.5" />
                      </svg>
                    </div>
                    <p className="drop-title">Drop a leaf image here</p>
                    <p className="drop-sub">or click to browse · JPEG, PNG</p>
                  </div>
                )}
              </div>

              <input
                ref={fileInputRef}
                type="file"
                accept="image/jpeg,image/png,image/jpg,image/webp"
                style={{ display: "none" }}
                onChange={(e) => handleFile(e.target.files[0])}
              />

              {error && (
                <div className="error-box">
                  <span>⚠</span> {error}
                </div>
              )}

              <button
                className={`predict-btn ${loading ? "loading" : ""}`}
                onClick={handlePredict}
                disabled={!image || loading}
              >
                {loading ? (
                  <><span className="spinner" /> Analyzing...</>
                ) : (
                  <><span>🔬</span> Analyze Leaf</>
                )}
              </button>

              <p className="tip">
                💡 For best results, upload a clear close-up photo of a single leaf on a plain background.
              </p>
            </>
          )}
        </div>

        {/* ── Results Section ────────────────────────────────────────── */}
        {/* Rendered only when a prediction result is successfully returned from the API */}
        {result && (
          <div ref={resultsRef} style={{ display: "flex", flexDirection: "column", gap: 24 }}>

            {/* Low Confidence Warning Banner */}
            {/* Shows a full-width amber warning if the model confidence is below 50% */}
            {result.prediction.confidence < 50 && (
              <div className="low-conf-banner">
                <span className="low-conf-banner-icon">⚠</span>
                <div>
                  <p className="low-conf-banner-title">Low confidence result</p>
                  <p className="low-conf-banner-sub">
                    For a more accurate diagnosis, retake the photo with the leaf flat,
                    well-lit, and filling most of the frame against a plain background.
                  </p>
                </div>
              </div>
            )}

            {/* Card 1 — Status Banner */}
            {/* High-level visual indicator of whether the plant is generally healthy or diseased */}
            <div className={`status-banner ${result.status}`}>
              <span className="status-icon">{result.status === "healthy" ? "✅" : "⚠️"}</span>
              <div>
                <div className="status-title">
                  {result.status === "healthy" ? "Healthy Plant" : "Disease Detected"}
                </div>
                <div className="status-sub">
                  {result.status === "healthy" ? "No disease signs found" : "Immediate attention recommended"}
                </div>
              </div>
            </div>

            {/* Card 2 — Primary Result */}
            {/* The core diagnosis details: specific plant, condition name, and confidence bar */}
            <div className="card">
              <div className="section-label">02 — Diagnosis</div>
              <div className="result-row">
                <span className="result-label">Plant</span>
                <span className="result-value">{result.prediction.plant}</span>
              </div>
              <div className="result-row">
                <span className="result-label">Condition</span>
                <span className="result-value condition">{result.prediction.condition}</span>
              </div>
              <div className="result-row">
                <span className="result-label">Confidence</span>
                <span className="result-value confidence" style={{ color: getConfidenceColor(result.prediction.confidence) }}>
                  {result.prediction.confidence}%
                </span>
              </div>
              <div className="conf-bar-bg">
                <div className="conf-bar-fill" style={{ width: `${result.prediction.confidence}%`, background: getConfidenceColor(result.prediction.confidence) }} />
              </div>

              {(() => {
                const explainer = getConfidenceExplainer(
                  result.prediction.confidence,
                  result.prediction.is_healthy
                );
                return (
                  <div className={`conf-explainer conf-explainer-${explainer.tone}`}>
                    <span className="conf-explainer-icon">{explainer.icon}</span>
                    <p className="conf-explainer-text">{explainer.text}</p>
                  </div>
                );
              })()}
            </div>

            {/* Card 3 — Severity Assessment */}
            {/* Uses an SVG semicircle to visually chart the confidence level into Low/Moderate/High zones */}
            <div className="card">
              <div className="section-label">03 — Severity Assessment</div>
              <SeverityGauge confidence={result.prediction.confidence} />
            </div>

            {/* Card 4 — Top 5 Predictions */}
            {/* A bar chart listing the top 5 highest probability classes predicted by the model */}
            <div className="card">
              <div className="section-label">04 — Top 5 Predictions</div>
              <div>
                {result.top5.map((item, i) => (
                  <div key={i} className={`pred-row ${i === 0 ? "pred-row-top" : ""}`}>
                    <span className="pred-rank">#{item.rank}</span>
                    <div className="pred-info">
                      <span className="pred-name">{item.plant} — {item.condition}</span>
                      <div className="pred-bar-track">
                        <div
                          className="pred-bar-fill"
                          style={{
                            width: `${item.confidence}%`,
                            background: i === 0 ? "#4a8c2a" : "#b4d4a0",
                            transition: `width ${0.4 + i * 0.1}s ease`,
                          }}
                        />
                      </div>
                    </div>
                    <span className={`pred-pct ${i === 0 ? "pred-pct-top" : ""}`}>
                      {item.confidence}%
                    </span>
                  </div>
                ))}
              </div>
            </div>

            {/* Card 5 — AI Focus Map (Grad-CAM) */}
            {/* Component that fetches and overlays the heatmap showing which leaf pixels drove the prediction */}
            {preview && image && <GradCAMCard preview={preview} imageFile={image} />}

            {/* Card 6 — Disease Information & Treatment */}
            {/* Contextual knowledge base explaining the detected condition and how to treat it */}
            {diseaseInfo && (
              <div className="card">
                <div className="section-label">06 — Disease Information</div>
                <div className="info-row">
                  <div className="info-label">What is it?</div>
                  <div className="info-text">{diseaseInfo.what}</div>
                </div>
                <div className="info-row">
                  <div className="info-label">How it spreads</div>
                  <div className="info-text">{diseaseInfo.spread}</div>
                </div>
                <div className="info-row">
                  <div className="info-label">Affected crops</div>
                  <div className="info-text">{diseaseInfo.crops}</div>
                </div>
                <div className="treatment-box">
                  <div className="treatment-header">
                    <span className="treatment-header-icon">🌱</span>
                    <span className="treatment-header-label">Treatment Recommendation</span>
                  </div>
                  <p className="treatment-text">{diseaseInfo.treatment}</p>
                </div>
                <div className="treatment-warning">
                  <span>⚠</span> Always verify with a certified agronomist before applying any treatment.
                </div>
              </div>
            )}

            {/* Action Buttons */}
            <div className="action-buttons">
              <button className="action-btn secondary" onClick={handleReset}>↺ Scan Another Leaf</button>
              <button className="action-btn primary" onClick={() => exportResultTxt(result)}>↓ Export Result</button>
            </div>
          </div>
        )}

        {/* ── Scan History ───────────────────────────────────────────── */}
        <div className="card">
          <div className="history-header">
            <div className="history-title-group">
              <span className="history-title">Scan History</span>
              {history.length > 0 && <span className="history-count">{history.length}</span>}
            </div>
            {history.length > 0 && (
              <div className="history-actions">
                <button className="history-btn export" onClick={() => exportCSV(history)}>⬇ Export CSV</button>
                <button className="history-btn clear" onClick={clearHistory}>✕ Clear</button>
              </div>
            )}
          </div>

          {history.length === 0 ? (
            <div className="empty-history">
              <div className="empty-history-icon">📋</div>
              <p>No scans yet. Upload a leaf image to get started.</p>
            </div>
          ) : (
            <div className="history-table-wrapper">
              <table className="history-table">
                <thead>
                  <tr>
                    <th>Image</th>
                    <th>Plant</th>
                    <th>Condition</th>
                    <th>Confidence</th>
                    <th>Status</th>
                    <th>Time</th>
                  </tr>
                </thead>
                <tbody>
                  {history.map((record) => (
                    <tr key={record.id}>
                      <td>
                        {record.preview ? (
                          <img src={record.preview} alt={record.plant} className="history-thumb" />
                        ) : (
                          <div className="history-thumb-placeholder">🌿</div>
                        )}
                      </td>
                      <td className="history-plant">{record.plant}</td>
                      <td className="history-condition">{record.condition}</td>
                      <td>
                        <span className="history-confidence" style={{ color: getConfidenceColor(record.confidence) }}>
                          {record.confidence}%
                        </span>
                      </td>
                      <td>
                        <span className={`status-pill ${record.status}`}>
                          {record.status === "healthy" ? "Healthy" : "Diseased"}
                        </span>
                      </td>
                      <td className="history-time">{record.timestamp}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      </main>
    </div>
  );
}

export default App;

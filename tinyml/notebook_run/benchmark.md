# LeafDoc quantization benchmark

| Metric | Float32 (Keras/TFLite) | INT8 TFLite (on ESP32) |
|---|---|---|
| Model size | 862.9 KB (.tflite) / 2846.4 KB (.keras) | **315.4 KB** |
| Size reduction | — | **2.74× smaller** |
| Validation accuracy | 94.72% | **95.09%** |
| Accuracy change | — | +0.37 pts |
| Float/INT8 prediction agreement | — | 98.67% |
| Weights / activations | float32 / float32 | int8 / int8 |
| Val accuracy — campus (10 imgs) | 100.00% | 100.00% |
| Val accuracy — plantvillage (1865 imgs) | 94.69% | 95.07% |

- Model: `leafdoc_mobilenetv1_025` (220,600 params, 64×64×3 input, 8 classes)
- Estimated tensor arena: 24.0 KB peak activations → 64 KB recommended
- Validation set: 1875 images

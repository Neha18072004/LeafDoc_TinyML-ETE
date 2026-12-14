// Host-side test of the ESP32 inference path.
//
// Compiles the SAME TensorFlow Lite Micro sources the firmware uses (from the
// Arduino library "TensorFlowLite_ESP32"), the SAME model_data.cc and the SAME
// op resolver as leafdoc.ino, and runs them on a Mac/PC over the validation
// images exported by export_host_test_data.py. Confirms that the TFLite Micro
// version on the ESP32 supports every op in the model and produces the same
// predictions as desktop TensorFlow Lite — before flashing any hardware.
//
// Build + run: see tools/run_host_test.sh

#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

#include "tensorflow/lite/micro/micro_error_reporter.h"
#include "tensorflow/lite/micro/micro_interpreter.h"
#include "tensorflow/lite/micro/micro_mutable_op_resolver.h"
#include "tensorflow/lite/schema/schema_generated.h"
#include "model_data.h"

// Deliberately generous so we can MEASURE what the model needs
// (arena_used_bytes); the firmware then uses that plus a margin.
constexpr int kArenaSize = 320 * 1024;
alignas(16) static uint8_t tensor_arena[kArenaSize];

int main(int argc, char** argv) {
  if (argc < 2) { std::printf("usage: %s file.bin [file2.bin ...]\n", argv[0]); return 1; }

  tflite::MicroErrorReporter reporter;
  const tflite::Model* model = tflite::GetModel(g_model_data);
  if (model->version() != TFLITE_SCHEMA_VERSION) { std::printf("schema mismatch\n"); return 1; }

  tflite::MicroMutableOpResolver<6> resolver;     // identical to leafdoc.ino
  resolver.AddConv2D(); resolver.AddDepthwiseConv2D(); resolver.AddMean();
  resolver.AddFullyConnected(); resolver.AddSoftmax(); resolver.AddReshape();

  tflite::MicroInterpreter interpreter(model, resolver, tensor_arena, kArenaSize, &reporter);
  if (interpreter.AllocateTensors() != kTfLiteOk) { std::printf("AllocateTensors failed\n"); return 1; }
  TfLiteTensor* input = interpreter.input(0);
  TfLiteTensor* output = interpreter.output(0);
  const int n_in = input->bytes, n_out = output->dims->data[output->dims->size - 1];
  std::printf("model %u bytes | arena used %zu of %d bytes | input %d bytes | %d classes\n",
              g_model_data_len, interpreter.arena_used_bytes(), kArenaSize, n_in, n_out);

  for (int f = 1; f < argc; f++) {
    FILE* fp = std::fopen(argv[f], "rb");
    if (!fp) { std::printf("cannot open %s\n", argv[f]); return 1; }
    int32_t n = 0; std::fread(&n, 4, 1, fp);
    int correct = 0, agree = 0;
    double total_ms = 0;
    std::vector<int8_t> buf(n_in);
    for (int i = 0; i < n; i++) {
      int32_t label, py_pred;
      std::fread(&label, 4, 1, fp); std::fread(&py_pred, 4, 1, fp);
      std::fread(buf.data(), 1, n_in, fp);
      std::memcpy(input->data.int8, buf.data(), n_in);
      auto t0 = std::chrono::steady_clock::now();
      if (interpreter.Invoke() != kTfLiteOk) { std::printf("Invoke failed\n"); return 1; }
      total_ms += std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
      int best = 0;
      for (int c = 1; c < n_out; c++) if (output->data.int8[c] > output->data.int8[best]) best = c;
      correct += best == label;
      agree += best == py_pred;
    }
    std::fclose(fp);
    std::printf("%s: %d images | TFLM accuracy %.2f%% | agreement with Python TFLite %.2f%% | %.1f ms/inference (host)\n",
                argv[f], n, 100.0 * correct / n, 100.0 * agree / n, total_ms / n);
  }
  return 0;
}

#!/bin/bash
# Runs ON the Colab VM. Downloads llama.cpp (CUDA build) and the Qwen4 35B
# coding model files. Safe to re-run: finished downloads are skipped.
# Progress goes to /content/model_setup.log; the last line is SETUP_DONE or SETUP_FAILED.
set -uo pipefail
LOG=/content/model_setup.log
exec >>"$LOG" 2>&1
echo "=== setup start $(date -u +%FT%TZ)"

LLAMA_TAG=b13041
CUDA=12.8
REL="https://github.com/ggml-org/llama.cpp/releases/download/$LLAMA_TAG"
LLAMA_DIR=/content/llama
MODEL_DIR=/content/models

fail() { echo "SETUP_FAILED: $*"; exit 1; }

mkdir -p "$LLAMA_DIR" "$MODEL_DIR"

# 1. llama.cpp server, GPU build plus its CUDA runtime libraries.
if [ -z "$(find "$LLAMA_DIR" -name llama-server -type f 2>/dev/null)" ]; then
  cd "$LLAMA_DIR" || fail "no llama dir"
  curl -fsSL -o llama.tgz "$REL/llama-$LLAMA_TAG-bin-ubuntu-cuda-$CUDA-x64.tar.gz" || fail "llama download"
  curl -fsSL -o cudart.tgz "$REL/cudart-llama-$LLAMA_TAG-bin-ubuntu-cuda-$CUDA-x64.tar.gz" || fail "cudart download"
  tar xzf llama.tgz && tar xzf cudart.tgz || fail "unpack"
  rm -f llama.tgz cudart.tgz
fi
SERVER=$(find "$LLAMA_DIR" -name llama-server -type f | head -1)
chmod +x "$SERVER"
echo "server: $SERVER"

# 2. Model files from Hugging Face (fast downloader).
pip install -q -U "huggingface_hub[hf_xet]" || fail "pip"
export HF_XET_HIGH_PERFORMANCE=1
hf download unsloth/Qwen4-35B-A3B-GGUF --include "UD-IQ4_XS/*" --local-dir "$MODEL_DIR" || fail "base model"
hf download wolfiesch/Qwen4-35B-A3B-omp-v3-lora Qwen4-35B-A3B-omp-v3-lora-f16.gguf --local-dir "$MODEL_DIR" || fail "lora"
hf download wolfiesch/Qwen4-35B-A3B-omp-v3-mtp-GGUF Qwen4-35B-A3B-omp-v3-mtp-Q4_K_M.gguf --local-dir "$MODEL_DIR" || fail "mtp draft"

nvidia-smi --query-gpu=name,memory.total,memory.used --format=csv,noheader
df -h /content | tail -1
echo "SETUP_DONE $(date -u +%FT%TZ)"

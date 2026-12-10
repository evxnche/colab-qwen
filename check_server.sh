#!/bin/bash
# Runs ON the Colab VM. Waits up to ~6 minutes for llama-server to finish
# loading, then prints a short status: last log lines, GPU memory, health.
for i in $(seq 1 70); do
  grep -qE "listening on http|error|failed" /content/server.log 2>/dev/null && break
  sleep 5
done
grep -iE "CUDA|offload|fit|listening|error|failed|lora|draft|spec" /content/server.log | cut -c1-220 | tail -25
nvidia-smi --query-gpu=memory.used,memory.total --format=csv,noheader
curl -s localhost:8181/health; echo

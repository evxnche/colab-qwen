#!/bin/bash
# Start Qwen4 35B (coding add-on) on a Colab L4 GPU and connect it to
# http://127.0.0.1:18181/v1 on this PC. Takes about 5 minutes from cold.
# Run from Windows with:  wsl -d Ubuntu-24.04 -- bash -lc ~/colab-qwen/start_qwen.sh
# Keep that window (or the process) open: WSL stops background work when nothing holds it.
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$DIR"
SESSION=qwen
GPU=${GPU:-L4}
KEY="$HOME/.ssh/colab_ed25519"
say() { echo "$(date '+%T') $*"; }
vm() { colab ssh -s "$SESSION" -i "$KEY" -- bash -lc "$1"; }

say "compute units before:"; colab usage || true

# 1. GPU session (retry while Google has no free L4s).
if colab sessions 2>/dev/null | grep -qw "$SESSION"; then
  say "session '$SESSION' already exists, reusing it"
else
  for i in $(seq 1 20); do
    colab new -s "$SESSION" --gpu "$GPU" && break
    say "no $GPU free yet (try $i/20), retrying in 30s"; sleep 30
  done
  colab sessions | grep -qw "$SESSION" || { say "could not get a $GPU GPU"; exit 1; }
fi

# 2. Upload and run the download script on the VM.
colab upload -s "$SESSION" "$DIR/setup.sh" /content/setup.sh
colab upload -s "$SESSION" "$DIR/launch.py" /content/launch.py
vm 'chmod +x /content/setup.sh; nohup /content/setup.sh > /content/setup.out 2>&1 < /dev/null &'
say "downloading llama.cpp and the 32 GB model (about 5 minutes)"
for i in $(seq 1 60); do
  sleep 20
  st=$(vm 'tail -1 /content/model_setup.log' 2>/dev/null | tr -d '\r')
  case "$st" in
    SETUP_DONE*) say "downloads done"; break ;;
    SETUP_FAILED*) say "setup failed: $st"; exit 1 ;;
  esac
done
case "$st" in SETUP_DONE*) ;; *) say "setup timed out: $st"; exit 1 ;; esac

# 3. Start the model server, detached on the VM (`colab exec` drops its
#    connection on long jobs, so it runs under setsid instead).
colab upload -s "$SESSION" "$DIR/check_server.sh" /content/check_server.sh
vm 'nohup setsid python3 /content/launch.py > /content/launch.out 2>&1 < /dev/null &'
say "loading the model onto the GPU (under a minute)"
vm 'bash /content/check_server.sh' | tail -3
vm 'curl -s localhost:8181/health' | grep -q ok || { say "server failed to start; see /content/server.log on the VM"; exit 1; }
say "server is up"

# 4. Connect this PC (tunnel + 30-minute idle auto-stop).
# This script then stays running until the watchdog ends, because WSL stops
# background processes once no Windows-side wsl.exe is holding it open.
"$DIR/tunnel_watchdog.sh" >> "$DIR/watchdog.log" 2>&1 < /dev/null &
wd=$!
for i in $(seq 1 30); do
  sleep 5
  if curl -s -m 5 http://127.0.0.1:18181/health | grep -q ok; then
    say "READY: http://127.0.0.1:18181/v1  (OpenCode model: colab-qwen/qwen4-35b-omp)"
    break
  fi
done
curl -s -m 5 http://127.0.0.1:18181/health | grep -q ok || say "tunnel not answering yet; see $DIR/watchdog.log"
wait "$wd"
say "watchdog ended; colab sessions now:"; colab sessions

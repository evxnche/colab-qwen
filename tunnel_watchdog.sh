#!/bin/bash
# Runs on this PC (inside WSL). Keeps 127.0.0.1:18181 connected to the Qwen
# server on the Colab VM, and stops the Colab session after IDLE_MIN minutes
# with no tokens processed, so it cannot quietly use up compute units.
export PATH="$HOME/.local/bin:$PATH"
DIR="$(cd "$(dirname "$0")" && pwd)"
SESSION=qwen
LPORT=18181
IDLE_MIN=30

echo $$ > "$DIR/watchdog.pid"
tunnel_pid=""
cleanup() { [ -n "$tunnel_pid" ] && kill "$tunnel_pid" 2>/dev/null; rm -f "$DIR/watchdog.pid"; }
trap cleanup EXIT
trap 'exit 0' TERM INT

log() { echo "$(date '+%F %T') $*"; }

session_alive() { colab sessions 2>/dev/null | grep -qw "$SESSION"; }

last_total=""
last_change=$(date +%s)
while true; do
  if [ -z "$tunnel_pid" ] || ! kill -0 "$tunnel_pid" 2>/dev/null; then
    if ! session_alive; then log "colab session gone, exiting"; exit 0; fi
    log "opening tunnel"
    ssh -N -o ExitOnForwardFailure=yes -L "127.0.0.1:$LPORT:127.0.0.1:8181" colab-qwen >>"$DIR/tunnel.log" 2>&1 &
    tunnel_pid=$!
    sleep 10
  fi
  total=$(curl -s -m 5 "http://127.0.0.1:$LPORT/metrics" |
    awk '/^llamacpp:(prompt_tokens_total|tokens_predicted_total) /{s+=$2} END{print s+0}')
  now=$(date +%s)
  if [ "$total" != "$last_total" ]; then last_total=$total; last_change=$now; fi
  if (( now - last_change >= IDLE_MIN * 60 )); then
    log "no use for $IDLE_MIN minutes, stopping colab session"
    colab stop -s "$SESSION"
    exit 0
  fi
  sleep 60
done

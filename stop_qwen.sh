#!/bin/bash
# Stop the Colab GPU session and the local tunnel, then confirm nothing is left running.
export PATH="$HOME/.local/bin:$PATH"
DIR="$(cd "$(dirname "$0")" && pwd)"
SESSION=qwen
[ -f "$DIR/watchdog.pid" ] && kill "$(cat "$DIR/watchdog.pid")" 2>/dev/null
rm -f "$DIR/watchdog.pid"
pkill -f "ssh -N .*colab-qwen" 2>/dev/null
colab stop -s "$SESSION" 2>&1
sleep 3
echo "sessions still running:"
colab sessions
echo "compute units:"
colab usage

# colab-qwen

Runs Qwen4-35B-A3B with the omp-v3 coding add-on (LoRA + matched MTP draft head)
on a Google Colab L4 GPU and exposes it on this PC as an OpenAI-style API at
`http://127.0.0.1:18181/v1` (model id `qwen4-35b-omp`, OpenCode model
`colab-qwen/qwen4-35b-omp`).

Windows setup: the Colab CLI only runs on Linux/macOS, so these scripts live in
WSL (`~/colab-qwen` in Ubuntu-24.04). WSL forwards `127.0.0.1:18181` to Windows.

## Use

Start (about 5 minutes; keep the process running, WSL stops background work once
nothing holds it open):

    wsl -d Ubuntu-24.04 -- bash -lc ~/colab-qwen/start_qwen.sh

Stop and confirm nothing is left running:

    wsl -d Ubuntu-24.04 -- bash -lc ~/colab-qwen/stop_qwen.sh

The tunnel watchdog also stops the Colab session after 30 minutes with no
tokens processed, and `launch.py` stops the server after 45 idle minutes.

## Files

| File | Runs on | Does |
|---|---|---|
| `start_qwen.sh` | PC (WSL) | Creates the `qwen` L4 session, runs setup, starts the server, opens the tunnel |
| `stop_qwen.sh` | PC (WSL) | Stops the session and tunnel, prints remaining sessions and units |
| `tunnel_watchdog.sh` | PC (WSL) | Keeps the ssh tunnel open; stops the session when idle |
| `setup.sh` | Colab VM | Downloads llama.cpp b13041 (CUDA 12.8) and the model files |
| `launch.py` | Colab VM | Starts `llama-server` on 127.0.0.1:8181 (`--fit on` offloads experts that do not fit) |
| `check_server.sh` | Colab VM | Waits for the server to load and prints its status |

The tunnel uses this `~/.ssh/config` entry:

    Host colab-qwen
      User root
      ProxyCommand ~/.local/bin/colab ssh --proxy-mode -s qwen -i ~/.ssh/colab_ed25519
      IdentityFile ~/.ssh/colab_ed25519
      StrictHostKeyChecking no
      UserKnownHostsFile /dev/null
      ServerAliveInterval 30

## Notes

- Colab allows one `colab ssh` per session; the tunnel holds it. Use
  `colab ssh --force` to get in for debugging, then restart the tunnel.
- `colab exec` drops its connection on long-running cells, so the server is
  started detached over ssh instead.
- Measured on 2026-12-10: downloads take about 2.5 minutes, the model loads in
  about 35 seconds and uses 21.5 of 23 GB GPU memory.

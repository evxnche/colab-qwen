# Runs ON the Colab VM through `colab exec -f launch.py --timeout 0`.
# Starts llama-server on 127.0.0.1:8181 and keeps this cell busy while it runs.
# Stops the server after IDLE_MIN minutes with no tokens processed.
import glob, os, re, subprocess, time, urllib.request

PORT = 8181
IDLE_MIN = 45
LOG = "/content/server.log"
M = "/content/models"


def first(pattern):
    hits = sorted(glob.glob(pattern, recursive=True))
    if not hits:
        raise SystemExit(f"missing: {pattern}")
    return hits[0]


server = first("/content/llama/**/llama-server")
model = first(f"{M}/UD-IQ4_XS/*-00001-of-*.gguf")
lora = first(f"{M}/Qwen4-35B-A3B-omp-v3-lora-f16.gguf")
mtp = first(f"{M}/Qwen4-35B-A3B-omp-v3-mtp-Q4_K_M.gguf")

# Keep Colab's own GPU driver path and add the folders holding llama.cpp's libraries.
env = dict(os.environ)
libdirs = sorted({os.path.dirname(p) for p in glob.glob("/content/llama/**/*.so*", recursive=True)})
env["LD_LIBRARY_PATH"] = ":".join(libdirs + ["/usr/lib64-nvidia", env.get("LD_LIBRARY_PATH", "")]).strip(":")

help_text = subprocess.run([server, "--help"], env=env, capture_output=True, text=True).stdout

args = [
    server, "-m", model,
    "--lora", lora,
    "-md", mtp, "--spec-type", "draft-mtp", "--spec-draft-n-max", "2", "-ngld", "99",
    "-c", "65536", "-np", "1",
    "-fa", "on", "-ctk", "q8_0", "-ctv", "q8_0",
    "--jinja", "--metrics",
    "--alias", "qwen4-35b-omp",
    "--host", "127.0.0.1", "--port", str(PORT),
]
# The 32 GB model is bigger than the L4's 22.5 GB, so some experts stay in normal memory.
if "--fit" in help_text:
    args += ["--fit", "on"]
else:
    args += ["-ngl", "99", "--n-cpu-moe", os.environ.get("QWEN_CPU_MOE", "14")]

subprocess.run(["pkill", "-f", "llama-server"], check=False)
time.sleep(2)
print("starting:", " ".join(args), flush=True)
proc = subprocess.Popen(args, env=env, stdout=open(LOG, "w"), stderr=subprocess.STDOUT,
                        start_new_session=True)


def tokens():
    try:
        body = urllib.request.urlopen(f"http://127.0.0.1:{PORT}/metrics", timeout=5).read().decode()
    except Exception:
        return None
    total = 0.0
    for name in ("llamacpp:prompt_tokens_total", "llamacpp:tokens_predicted_total"):
        m = re.search(rf"^{re.escape(name)}\s+([0-9.e+]+)", body, re.M)
        if m:
            total += float(m.group(1))
    return total


last_total, last_change = None, time.time()
while proc.poll() is None:
    time.sleep(60)
    t = tokens()
    if t is not None and t != last_total:
        last_total, last_change = t, time.time()
    idle = (time.time() - last_change) / 60
    print(f"alive, idle {idle:.0f} min", flush=True)
    if idle >= IDLE_MIN:
        print(f"idle for {IDLE_MIN} min, stopping server", flush=True)
        proc.terminate()
        break
print("server exited with", proc.wait(), flush=True)

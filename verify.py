"""Wake the analog sink with silence and check PipeWire's live plugin controls."""
import json
import math
import re
import subprocess as sp
import time
from pathlib import Path

sink = "alsa_output.pci-0000_c4_00.6.analog-stereo"
script = Path("usr/local/share/wireplumber/scripts/zenbook-embedded.lua").read_text()
bands = re.findall(r"^  \{ (\d+), ([\d.]+)(?:, ([\d.]+), (\d+))? \},", script, re.M)
if len(bands) != 18:
    raise SystemExit("Expected 18 EQ bands.")


def read(*args):
    return sp.check_output(args, text=True, timeout=5)


def active_port():
    devices = json.loads(read("pactl", "-f", "json", "list", "sinks"))
    return next(d["active_port"] for d in devices if d["name"] == sink)


port = active_port()
if port not in ("analog-output-speaker", "analog-output-headphones"):
    raise SystemExit(f"Unexpected analog port: {port}")
nodes = json.loads(read("pw-dump"))
node = next(n for n in nodes if n["type"].endswith(":Node")
            and n["info"]["props"].get("node.name") == sink)
# Opening stdin as a pipe avoids changing the default output or system volume.
cmd = ["pw-cat", "--raw", "-p", "--target", sink, "--rate", "48000",
       "--channels", "2", "--format", "f32", "-"]
with sp.Popen(cmd, stdin=sp.PIPE) as player:
    try:
        player.stdin.write(bytes(4096))
        player.stdin.flush()
        time.sleep(.4)
        props = read("pw-cli", "enum-params", str(node["id"]), "Props")
    finally:
        player.terminate()
controls = dict(re.findall(r'String "([^"]+)"\s+(?:Float|Int) ([-.0-9]+)', props))
if active_port() != port or "audioconvert.filter-graph" not in props:
    raise SystemExit("Audio route changed or filter graph unavailable. Retry.")
if port == "analog-output-headphones":
    if any(key.startswith(("eq:", "max:")) for key in controls):
        raise SystemExit("Unexpected processing on headphones.")
    print("Headphone bypass verified. Unplug and run ./install.sh --check to test speakers.")
    raise SystemExit(0)

expected = {"max:rel": 25, "max:gain": 0, "max:thresh": 0}
for index, (frequency, gain, q, mode) in enumerate(bands):
    for channel in "lr":
        for key, value in dict(ft=1, fm=mode, s=0, f=frequency, q=q, g=gain).items():
            expected[f"eq:{key}{channel}_{index}"] = float(value)
for channel in "lr":
    for index in range(len(bands), 32):
        expected[f"eq:ft{channel}_{index}"] = 0
bad = [k for k, v in expected.items()
       if k not in controls or not math.isclose(float(controls[k]), v, abs_tol=1e-5)]
if bad:
    raise SystemExit(f"{len(bad)} controls missing or different, starting with {bad[0]}.")
print("Verified 18 Brighter bands per channel, unused bands disabled, and ZaMaximX2.")

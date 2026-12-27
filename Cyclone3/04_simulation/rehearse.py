"""Run the FPGA design in ModelSim at the UART pins and show the second frame."""
import argparse
from pathlib import Path
import subprocess
import sys
import tempfile

import cv2
import numpy as np

parser = argparse.ArgumentParser()
root = Path(__file__).resolve().parents[1]
parser.add_argument("--project", type=Path, default=root)
parser.add_argument("--image", type=Path)
parser.add_argument("--frames", type=int, default=0, help="Video frames to simulate (0 = all)")
parser.add_argument("--fps", type=float, default=0, help="Video sample rate (0 = source rate)")
args = parser.parse_args()
import math
if args.frames < 0 or not math.isfinite(args.fps) or args.fps < 0:
    parser.error("Frame limit and sample rate must be nonnegative.")
project = args.project.resolve()
host = project / "01_python_host"
sim = project / "04_simulation"
out = root.parent / "Results"
scratch_root = root.parent / "Temp"
out.mkdir(exist_ok=True)
scratch_root.mkdir(exist_ok=True)
default_photo = host / "test.jpg"
if not default_photo.is_file():
    default_photo = project / "USB_Blaster_Quality/host/test.jpg"
photo = (args.image or default_photo).resolve()
sys.dont_write_bytecode = True
sys.path.insert(0, str(host))
sys.path.insert(0, str(sim))
from frame_input import prepare_frame
from make_vectors import write


def simulate(params, vectors, dump=None):
    cmd = ["vsim", "-c", "-t", "1ps", *params, "work.tb_top_uart", f"+VEC={vectors}"]
    if dump:
        cmd.append(f"+DUMP={dump}")
    cmd.extend(["-do", "run -all; quit -f"])
    result = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    lines = result.stdout.splitlines()
    if result.returncode or not any("TB_RESULT: PASS" in line for line in lines):
        raise SystemExit(result.stdout)
    print(next(line for line in lines if "TB_RESULT: PASS" in line), flush=True)


img = cv2.imread(str(photo))
if img is None:
    from video_simulation import simulate_video
    with tempfile.TemporaryDirectory(prefix="simulation_", dir=scratch_root) as work:
        simulate_video(photo, args.frames, args.fps, project, Path(work), out / "simulation-preview.mp4")
    sys.exit(0)
gray = np.minimum(prepare_frame(img, 160, 120), 254)
import os
with tempfile.TemporaryDirectory(prefix="simulation_", dir=scratch_root) as temp:
    original = Path.cwd()
    scratch = Path(temp)
    try:
        os.chdir(scratch)
        write("photo", [gray, gray])
        write("noise", list(np.random.default_rng(4).integers(0, 255, (3, 8, 12))))
        subprocess.run(["vlib", "work"], check=True)
        rtl = sorted((project / "02_fpga_rtl").glob("*.v"))
        subprocess.run(["vlog", *rtl, sim / "tb_top_uart.v"], check=True)
        simulate(["-GW=12", "-GH=8", "-GNF=3", "-GBAUD=115200"], "noise")
        simulate(["-GW=160", "-GH=120", "-GNF=2", "-GBAUD=5000000"], "photo", "returned.hex")
        values = [int(s, 16) for s in Path("returned.hex").read_text().split()]
        edges = np.array(values, dtype=np.uint8).reshape(2, 120, 160)[1]
        simulate(["-GW=160", "-GH=120", "-GNF=2", "-GBAUD=5000000", "-GMODE=0"], "photo", "magnitude.hex")
        magnitudes = [int(s, 16) for s in Path("magnitude.hex").read_text().split()]
        magnitude = np.array(magnitudes, dtype=np.uint8).reshape(2, 120, 160)[1]
        preview = cv2.resize(np.hstack((gray, magnitude, edges)), (1440, 360), interpolation=cv2.INTER_NEAREST)
        if not cv2.imwrite(str(out / "simulation-preview.png"), preview):
            raise SystemExit("Could not save simulation-preview.png")
        print("Saved", out / "simulation-preview.png")
    finally:
        os.chdir(original)


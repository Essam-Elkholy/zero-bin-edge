"""Regression of the FPGA design with Icarus Verilog.   python run_tests.py [--quick]"""
import subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from make_vectors import write
HERE = Path(__file__).resolve().parent
RTL = [str(p) for p in sorted((HERE.parent / "02_fpga_rtl").glob("*.v"))]
QUICK = "--quick" in sys.argv
rng = np.random.default_rng(1)
tmp = Path(tempfile.mkdtemp()); fails = 0

def sim(top, params, vec, n):
    exe = tmp / f"s{n}"
    subprocess.run(["iverilog", "-g2005", "-o", str(exe), "-s", top] + [f"-P{top}.{k}={v}" for k, v in params.items()]
                   + RTL + [str(HERE / f"{top}.v")], check=True)
    return subprocess.run(["vvp", "-n", str(exe), f"+VEC={vec}"], capture_output=True, text=True).stdout

def case(name, frames, top="tb_pipeline_unit", **kw):
    global fails
    case.n += 1; vec = tmp / f"v{case.n}"; write(vec, frames)
    h, w = frames[0].shape
    out = sim(top, dict(W=w, H=h, NF=len(frames), **kw), vec, case.n)
    ok = "TB_RESULT: PASS" in out; fails += not ok
    print(("PASS " if ok else "FAIL ") + name, "" if ok else "\n" + out)
    if name.startswith("QQVGA photo") or name.startswith("QVGA"): print("     ", [l for l in out.splitlines() if "clocks" in l][0])
case.n = 0

def smooth(h, w):
    y, x = np.mgrid[:h, :w]; im = np.zeros((h, w))
    for _ in range(6): im += rng.uniform(-80, 80) * (((x-rng.uniform(0, w))/rng.uniform(4, w/2))**2 + ((y-rng.uniform(0, h))/rng.uniform(4, h/2))**2 < 1)
    return np.clip(im + 110 + rng.normal(0, 4, (h, w)), 0, 254).astype(np.uint8)

step = np.full((120, 160), 40, np.uint8); step[20:100, 20:75] = 60; step[25:95, 95:145] = 220
tie = np.zeros((120, 160), np.uint8)
for a, v in ((30, 80), (60, 160), (90, 240)): tie[:, a:a+30] = v
tie[:, 120:] = 0
case("small random, 12 frames", [rng.integers(0, 255, (12, 16)) for _ in range(12)])
case("small random with gaps", [rng.integers(0, 255, (12, 16)) for _ in range(12)], GAPS=1)
case("small structured, 20 frames", [smooth(24, 32) for _ in range(20)])
case("discard half a frame", [smooth(24, 32) for _ in range(3)], ABORT=1)
case("blank and saturated keep the threshold", [smooth(24, 32), np.zeros((24, 32)), np.full((24, 32), 254), smooth(24, 32)])
case("QQVGA corner frames", [np.zeros((120, 160)), step, tie, step])
case("QQVGA photo-like, sent twice", [smooth(120, 160)] * 2)
case("UART end to end, small", [smooth(12, 16) for _ in range(4)], top="tb_top_uart", MODE=1)
case("UART end to end, magnitude mode", [smooth(12, 16) for _ in range(3)], top="tb_top_uart", MODE=0)
case("UART discard half a frame", [smooth(12, 16) for _ in range(3)], top="tb_top_uart", ABORT=1)
if not QUICK:
    for i in range(6): case(f"QQVGA noise {i}", [np.clip(smooth(120, 160) + rng.normal(0, 25, (120, 160)), 0, 254) for _ in range(2)])
    case("QVGA random (widest histogram)", [rng.integers(0, 2, (240, 320)) * 254, rng.integers(0, 255, (240, 320))])
    case("UART QQVGA, sent twice", [smooth(120, 160)] * 2, top="tb_top_uart")
print("ALL PASS" if not fails else f"{fails} FAILED"); sys.exit(bool(fails))

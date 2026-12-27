"""Reproduce the RTL verification table: three 160x120 images, each streamed twice through the RTL."""
import re, subprocess, sys, tempfile
from pathlib import Path
import numpy as np
from PIL import Image
from make_vectors import write
from core_model import centered
HERE = Path(__file__).resolve().parent
if "--vectors-only" in sys.argv:                               # for ModelSim, see run_sim.do
    for f in sorted((HERE / "paper_images").glob("*.png")):
        img = np.array(Image.open(f)); write(HERE / "vectors" / f.stem.split("_")[0], [img, img])
    print("vectors written"); sys.exit(0)
RTL = [str(p) for p in sorted((HERE.parent / "02_fpga_rtl").glob("*.v"))]
tmp = Path(tempfile.mkdtemp()); exe = tmp / "sim"
subprocess.run(["iverilog", "-g2005", "-o", str(exe), "-s", "tb_pipeline_unit"] + RTL + [str(HERE / "tb_pipeline_unit.v")], check=True)
tot = np.zeros(3, int)
print(f"{'image':16s} RTL T  Py T  interior diff  full-frame diff  interior at RTL T")
for f in sorted((HERE / "paper_images").glob("*.png")):
    img = np.array(Image.open(f)); vec = tmp / f.stem
    t_rtl = write(vec, [img, img])[-1]
    out = subprocess.run(["vvp", "-n", str(exe), f"+VEC={vec}", f"+DUMP={vec}/dump.txt"], capture_output=True, text=True).stdout
    assert "TB_RESULT: PASS" in out, out                       # RTL equals the streaming model
    edge = np.loadtxt(vec / "dump.txt", dtype=int)[19200:, 1].reshape(120, 160).astype(bool)   # pass 2, from the RTL
    aligned = np.zeros_like(edge); aligned[3:-3, 3:-3] = edge[6:, 6:]
    thin, t_py = centered(img); inner = np.s_[3:-3, 3:-3]
    d = aligned != (thin >= t_py); same = aligned != (thin >= t_rtl)
    row = np.array([d[inner].sum(), d.sum(), same[inner].sum()]); tot += row
    print(f"{f.stem[:-8]:16s} {t_rtl:4d} {t_py:5d} {row[0]:6d} / 17556 {row[1]:7d} / 19200 {row[2]:8d}")
    clk = re.search(r"clocks: (.*)", out)[1]; print("   clocks:", clk)
print(f"{'total':28s}{tot[0]:6d} / 52668 {tot[1]:7d} / 57600 {tot[2]:8d}")

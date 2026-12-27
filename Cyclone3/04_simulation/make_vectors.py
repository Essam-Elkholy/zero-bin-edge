"""Write in/mag/edge/thr .hex files for tb_pipeline_unit and tb_top_uart from the integer model."""
import sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "01_python_host"))
from core_model import stream

def write(folder, frames, reset_threshold=40):
    folder = Path(folder); folder.mkdir(parents=True, exist_ok=True)
    out = {k: [] for k in ("in", "mag", "edge", "thr", "uart_in")}
    prev = reset_threshold
    for f in frames:
        f = np.minimum(np.asarray(f), 254).astype(np.uint8)      # 0xFF is the UART start marker
        thin, new = stream(f, prev)
        out["in"] += f.ravel().tolist(); out["mag"] += thin.ravel().tolist()
        out["edge"] += np.where(thin >= prev, 255, 0).ravel().tolist(); out["thr"].append(new)
        out["uart_in"] += [255] + f.ravel().tolist()
        prev = new
    for k, v in out.items():
        (folder / f"{k}.hex").write_text("".join(f"{int(x):02x}\n" for x in v))
    return out["thr"]

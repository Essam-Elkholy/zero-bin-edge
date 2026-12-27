"""Send one image twice to the programmed board and compare every returned byte with the model.
    pip install pyserial numpy pillow
    python check_board.py COM5 ../04_simulation/paper_images/BloodMNIST_160x120.png [--baud 115200]
Open SW6.1 (edge mode). The baud rate must match BAUD_RATE in top_cyclone3_sobel_otsu.v."""
import argparse, sys, time
from pathlib import Path
import numpy as np
from PIL import Image
sys.path.insert(0, str(Path(__file__).resolve().parent))
from core_model import stream

def exchange(port, img):
    port.reset_input_buffer(); t0 = time.perf_counter()
    port.write(b"\xff" + img.tobytes()); back = port.read(img.size)
    if len(back) != img.size: sys.exit(f"received {len(back)} of {img.size} bytes: check wiring, baud rate, and SW6.1")
    time.sleep(0.01)                                    # the threshold sweep needs less than 0.5 ms
    return np.frombuffer(back, np.uint8).reshape(img.shape), time.perf_counter() - t0 - 0.01

def check(port, img):
    thin, t = stream(img)
    exchange(port, img)                                 # pass 1 computes the threshold
    got, sec = exchange(port, img)                      # pass 2 applies it
    bad = int((got != np.where(thin >= t, 255, 0)).sum())
    print(f"threshold {t} (compare with the LEDs: {t:08b})   mismatches {bad} / {img.size}   frame time {sec*1000:.1f} ms")
    return bad

if __name__ == "__main__":
    a = argparse.ArgumentParser(); a.add_argument("port"); a.add_argument("image"); a.add_argument("--baud", type=int, default=115200); a = a.parse_args()
    import serial
    img = np.minimum(np.array(Image.open(a.image).convert("L").resize((160, 120), Image.BILINEAR)), 254).astype(np.uint8)
    with serial.Serial(a.port, a.baud, timeout=10) as p: sys.exit(check(p, img) != 0)

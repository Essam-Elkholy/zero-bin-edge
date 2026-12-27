<div align="center">

# Zero-Bin Edge Detection

### Python → ESP32-CAM → Cyclone III FPGA

![HDL](https://img.shields.io/badge/HDL-Verilog-blue) ![Python](https://img.shields.io/badge/Python-3.9+-yellow) ![FPGA](https://img.shields.io/badge/FPGA-Cyclone%20III-blueviolet) ![MCU](https://img.shields.io/badge/MCU-ESP32--CAM-red) ![Synthesis](https://img.shields.io/badge/Synthesis-Quartus%20II%2013.1-orange) ![Simulation](https://img.shields.io/badge/Simulation-ModelSim-ff69b4)

Sobel + Otsu edge detection that ignores the zero bin.<br>
Our Seminar and PBL project at E-JUST (2026).

| **50 MHz** | **69.30 MHz** | **3,606** | **≤ 0.822 ms** | **32.42 ms** | **99.98%** | **0 / 19,200** |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| FPGA clock | Fmax | logic elements | FPGA core time per frame (cycle count) | ESP32 time per frame | RTL vs Python (inside) | ESP32 pixel mismatches |

</div>

---

## Table of Contents

1. [The idea](#the-idea)
2. [Edge results](#edge-results)
3. [Classification results](#classification-results)
4. [FPGA](#fpga-cyclone-iii)
5. [ESP32-CAM](#esp32-cam)
6. [How to run it](#how-to-run-it)
7. [Folders](#folders)
8. [Team](#team)

---

## The idea

We clean the image with a 3x3 median filter, find edges with Sobel, make them thin, and then let Otsu choose the threshold.

The problem: after thinning, most pixels are zero (about 63% to 73% in our tests). All these zeros pull the threshold down, so we get extra weak edges.

Our fix is simple: **we do not count the zeros in the histogram**, and we never let the threshold go below 10.

### Steps

1. **Median 3x3**: removes salt and pepper noise.
2. **Sobel**: finds how fast the brightness changes. We use `(|Gx| + |Gy|) >> 1`, limited to 255.
3. **Non-maximum suppression**: keeps only the strongest pixel across each edge.
4. **Otsu**: builds a histogram and picks the best threshold, without the zero bin.
5. **Threshold**: pixels at or above `T` become white, the rest black.

`T = max(t* + 1, 10)`, where `t*` is the Otsu split. All of it uses integers and no division.

![Effect of removing the zero bin](Results/Edge-Comparisons/Otsu-zero-bin-comparison.png)

`V0` counts the zeros. `V3` is our version.

## Edge results

Dark and noisy inputs (half brightness + 5% salt and pepper). Columns: clean input, noisy input, OpenCV Canny (no median filter), `V0`, and `V3` (ours).

### Blood cells

![Blood cells](Results/Edge-Comparisons/BloodMNIST-edge-methods.png)

### Chest X-ray

![Chest X-ray](Results/Edge-Comparisons/PneumoniaMNIST-edge-methods.png)

### Tissue

![Tissue](Results/Edge-Comparisons/PathMNIST-edge-methods.png)

### Skin

![Skin](Results/Edge-Comparisons/DermaMNIST-edge-methods.png)

### Breast ultrasound

![Breast ultrasound](Results/Edge-Comparisons/BreastMNIST-edge-methods.png)

## Classification results

We trained CNNs on MedMNIST (64x64) to see if edge images are still useful. These are ResNet-18 accuracies on dark, noisy test images (half brightness + 5% salt and pepper), with 3 seeds. All three columns come from the same run ([notebook 04](ML/04_median_raw_control.ipynb), [result files](Results/ML/median_control/)).

| Dataset | Normalized image | Median + normalized image | Our edges (V3) | V3 stream vs median image |
|---|---|---|---|---|
| PneumoniaMNIST | 63.1% | 85.6% | 83.0% | 14x smaller |
| BloodMNIST | 38.1% | 90.5% | 61.7% | 46x smaller |
| PathMNIST | 27.7% | 72.0% | 36.6% | 34x smaller |

The edges are made for links with little bandwidth. On chest X-rays they keep almost all of the accuracy at a much smaller size. On images that need color or texture, the median-filtered image is much better. This is a research project and not a medical tool.

Removing the zeros also made the compressed edge maps about 19% to 34% smaller.

## FPGA (Cyclone III)

The design described in the paper is in [`Cyclone3/`](Cyclone3/README.md): Verilog in `02_fpga_rtl/`, the Quartus project in `03_quartus_project/`, and the tests in `04_simulation/`. Two separate demos run over the USB-Blaster cable:

| Version | Connection | Threshold comes from |
|---|---|---|
| **Main design** (`02_fpga_rtl/`) | UART | the previous frame, so no external frame buffer |
| Live video (`FPGA_Bulk_Video/`) | USB-Blaster | the current frame |
| Single image (`USB_Blaster_Quality/`) | USB-Blaster | see the code in its `rtl/` folder |

![Processing stages in ModelSim](Results/Cyclone3/ModelSim-processing-stages.png)

Post-fit results of the main design, with its UART wrapper (Quartus II 13.1, EP3C120F780C7):

| Resource | Used |
|---|---|
| Logic elements | 3,606 (3%) |
| Registers | 2,026 (2%) |
| Memory bits | 30,320 (<1%) |
| M9K blocks | 7 (2%) |
| 9-bit multipliers | 23 (4%) |
| Maximum clock (slow, 85 °C) | 69.30 MHz (we run at 50 MHz) |

To compile it yourself, run `Cyclone3/03_quartus_project/RUN_QUARTUS.cmd`. The Quartus summaries are in `Cyclone3/03_quartus_project/reports/`.

We compared it with Python after shifting the output by 3 pixels. It matched 99.24% of the full image and 99.98% of the inside. With the same threshold, the inside had no differences.

![RTL and Python differences](Results/Cyclone3/ModelSim-RTL-vs-Python-disagreements.png)

Orange dots are on the border. Cyan dots are inside, and come from a threshold difference of 1.

### UART simulation preview

![UART simulation preview](Results/simulation-preview.png)

[Watch the simulation video](Results/simulation-preview.mp4)

## ESP32-CAM

The camera does all the processing and shows the result in the browser.

**Blood cell**

![Blood cell live](Results/ESP32/BloodMNIST-live-edges.png)

**Chest X-ray**

![Chest X-ray live](Results/ESP32/PneumoniaMNIST-live-edges.png)

**Tissue**

![Tissue live](Results/ESP32/PathMNIST-live-edges.png)

| Measurement | Result |
|---|---|
| Image size | 160x120 grayscale |
| Processing time (average) | 32.42 ms |
| Browser speed (average) | 5.95 FPS |
| Different pixels vs Python (one frame) | 0 of 19,200 |

The browser is slower than the processing because it also has to send and draw the images. Demo videos: [blood cell](Results/ESP32/BloodMNIST-live-demo.mp4), [chest X-ray](Results/ESP32/PneumoniaMNIST-live-demo.mp4). More details in [measurements](Results/ESP32/measurements.md).

## How to run it

You need Windows and Python 3.9 or newer.

```
git clone https://github.com/Essam-Elkholy/zero-bin-edge.git
cd zero-bin-edge
python -m pip install -r requirements.txt
.\Run-Demo.cmd
```

If you want a separate Python environment, run `python -m venv .venv`, then install with `.\.venv\Scripts\python.exe -m pip install -r requirements.txt`. The scripts will use it automatically.

`Run-Demo.cmd` opens one window where you can choose what to run. You only need the hardware for the part you want to try.

**ESP32-CAM**

The measurements above use the firmware image `ESP/Live_Colab/LiveOtsuCam-flash-at-0x0.bin` (flash it at 0x0). The Arduino sketch in `ESP/LiveOtsuCam/` is an earlier version without median filter and thinning.

1. Open `ESP/LiveOtsuCam/LiveOtsuCam.ino` in Arduino IDE (with the ESP32 board package).
2. Check that the pins in `camera_board.h` match your board, then upload.
3. Connect your laptop to the Wi-Fi `Otsu-Cam` (password `Camera160`).
4. Press **Open live camera** in the app.

**Cyclone III FPGA**

You need the EP3C120F780C7 board, USB-Blaster and Quartus II 13.1 (`quartus_stp` must be on PATH).

- Live video: program `Cyclone3/FPGA_Bulk_Video/video160.sof`, then choose **Run Camera**. See the [live video notes](Cyclone3/FPGA_Bulk_Video/README.md).
- Single image test: program `Cyclone3/USB_Blaster_Quality/cyclone3_jtag_quality.sof`, open SW0, then choose **Check FPGA**.

**No board?**

You can still run the simulation. You need ModelSim (`vlib`, `vlog`, `vsim` on PATH). See the [design notes](Cyclone3/README.md).

**Tests (optional)**

With Icarus Verilog installed, this runs the quick RTL test (about 1 minute):

```
cd Cyclone3/04_simulation
python run_tests.py --quick
```

### Common problems

- **`quartus_stp` not found:** add the Quartus `bin` folder to PATH and open a new terminal.
- **FPGA does not answer:** the board loses its program when powered off, so program it again. Also check that the `.sof` file matches what you want to run.
- **Single image test shows no edges:** check that SW0 is open.
- **Camera page does not open:** make sure the laptop is still connected to `Otsu-Cam`.

## Folders

| Folder | What is inside |
|---|---|
| `App/` | The demo window and run scripts |
| `Cyclone3/` | Verilog, Quartus projects, Python model and tests |
| `ESP/` | ESP32-CAM code |
| `ML/` | Training, ablation, and robustness experiments (Colab, T4 GPU) |
| `Results/` | Images, videos and measurements |

## Team

Mohamed Awad, Essam Mohamed, Mohamed Ashraf, AlBaraa Hesham, Mohamed Raafat

Supervised by Dr. Adel Bedair. Thanks to Prof. Mohammed Sharaf Sayed for the FPGA lab access.

## License

See [LICENSE](LICENSE).

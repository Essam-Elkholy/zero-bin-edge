# Cyclone III design

The FPGA design described in the paper: median → Sobel + direction → NMS → zero-bin-gated exact Otsu
(applied to the next frame) → binarization. No divider and no external frame buffer.

| Folder | Contents |
|---|---|
| `02_fpga_rtl/` | `sobel_otsu_core.v` (the core) and `top_cyclone3_sobel_otsu.v` (UART wrapper for the board) |
| `03_quartus_project/` | Quartus II 13.1 project for EP3C120F780C7 |
| `04_simulation/` | Self-checking testbenches, regression, and the three 160×120 images of the paper |
| `01_python_host/` | Bit-exact integer model in Python and the board check over UART |
| `USB_Blaster_Quality/`, `FPGA_Bulk_Video/` | Separate demos over the USB-Blaster with their own RTL. They use a different Otsu block and are not the design of the paper. |

## Simulation

With [Icarus Verilog](https://steveicarus.github.io/iverilog/), NumPy, and Pillow:

```
cd Cyclone3/04_simulation
python run_tests.py --quick       # about 1 minute; without --quick about 4 minutes
python verify_paper_images.py     # RTL verification table of the paper
```

Expected output of the second command (each image is streamed twice; pass 2 is compared):

| Image | T, RTL | T, Python | Interior differences | Full-frame differences | Interior, same T |
|---|---|---|---|---|---|
| BloodMNIST | 55 | 54 | 13 / 17,556 | 59 / 19,200 | 0 |
| PathMNIST | 104 | 104 | 0 / 17,556 | 207 / 19,200 | 0 |
| PneumoniaMNIST | 60 | 60 | 0 / 17,556 | 169 / 19,200 | 0 |

The RTL output is shifted by (3, 3) and has a 3-pixel border without results. The other differences
come from the border: it is missing in the RTL histogram, which moves the BloodMNIST threshold by one.

ModelSim: `python verify_paper_images.py --vectors-only`, then `vsim -c -do run_sim.do`.

## Timing in clock cycles

| Step | Cycles | At 50 MHz |
|---|---|---|
| Streaming 160×120 pixels | 19,200 | 0.384 ms |
| Drain, sweep (85 per valid split), and histogram clear | at most 21,898 | 0.438 ms |
| Frame total | at most 41,098 | 0.822 ms |

## Synthesis

```
cd Cyclone3/03_quartus_project
quartus_sh -t compile.tcl
```

On Windows you can double-click `03_quartus_project/RUN_QUARTUS.cmd` instead. Both compile the project and write the resource and timing figures to `paper_numbers.txt`. The summaries of the build in the paper are in `03_quartus_project/reports/`.

## Board

Connect a 3.3 V USB-UART adapter to HSMC port B (J9 pin 41 = FPGA RX, pin 42 = FPGA TX, and ground),
program `03_quartus_project/project_cyclone3.sof`, open SW6.1, and run

```
cd Cyclone3/01_python_host
python check_board.py COM5 ../04_simulation/paper_images/BloodMNIST_160x120.png
```

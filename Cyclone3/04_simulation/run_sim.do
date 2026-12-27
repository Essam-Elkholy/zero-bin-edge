# ModelSim: cd to this folder, then   vsim -c -do run_sim.do
# First create the vectors with        python verify_paper_images.py --vectors-only
vlib work
vlog ../02_fpga_rtl/*.v tb_pipeline_unit.v
foreach v {BloodMNIST PathMNIST PneumoniaMNIST} {
    vsim -t 1ps work.tb_pipeline_unit +VEC=vectors/$v
    run -all
}
quit -f

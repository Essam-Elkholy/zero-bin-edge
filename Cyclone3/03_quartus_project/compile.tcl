# Full compilation and a short report for the paper.
#   quartus_sh -t compile.tcl        (Quartus II 13.1, run inside this folder)
load_package flow
load_package report
project_open project_cyclone3
execute_flow -compile
set out [open paper_numbers.txt w]
proc say {s} { global out; puts $s; puts $out $s }
load_report
say "=== Fitter summary"
foreach p [get_report_panel_names] {
    if {[string match "Fitter||Fitter Summary" $p] || [string match "*Fmax Summary" $p]
        || [string match "*Multicorner Timing Analysis Summary" $p]
        || [string match "*Fitter Resource Utilization by Entity" $p]
        || [string match "*Fitter DSP Block Usage Summary" $p]} {
        say "\n--- $p"
        set n [get_number_of_rows -name $p]
        for {set i 0} {$i < $n} {incr i} { say [join [get_report_panel_row -name $p -row $i] " | "] }
    }
}
unload_report
close $out
project_close
puts "\nWritten: paper_numbers.txt"

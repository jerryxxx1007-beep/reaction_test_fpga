# Run in proj_tasks: vsim -c -do ../reaction_test_fpga/sim/arcade.do
onerror {quit -code 1}
set rtl ../reaction_test_fpga/rtl
set sim ../reaction_test_fpga/sim
if {![file isdirectory arcade_work]} {vlib arcade_work}
foreach f [glob $rtl/*.v] {vlog -work arcade_work $f}
vlog -sv -work arcade_work $rtl/neuro_arcade.sv $sim/arcade_test.sv $sim/arcade_board_test.sv $sim/rx_test.sv $sim/stroop_test.sv
foreach test {stroop_test rx_test arcade_test arcade_board_test} {
 vsim -onfinish stop arcade_work.$test
 run -all
 quit -sim
}
quit -f

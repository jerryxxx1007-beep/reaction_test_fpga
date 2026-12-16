#=============================================================================
# Script      : sim_reaction_test.do
# Project     : Visual Reaction Speed Test (Module 1)
# Simulator   : ModelSim / QuestaSim
# Description : Compile all Verilog sources and run the reaction test sim.
#
# Usage:
#   vsim -do sim_reaction_test.do
#   or in the ModelSim transcript window:
#     do sim_reaction_test.do
#=============================================================================

# -------------------------------------------------------------------
# Step 1: Create work library
# -------------------------------------------------------------------
if {[file exists work]} {
    vdel -lib work -all
}
vlib work

# -------------------------------------------------------------------
# Step 2: Compile RTL source files (order: leaf modules first)
# -------------------------------------------------------------------
vlog +acc -sv -work work \
    ../rtl/button_debounce.v \
    ../rtl/random_wait.v \
    ../rtl/reaction_timer.v \
    ../rtl/seg7_driver.v \
    ../rtl/lcd_driver.v \
    ../rtl/lcd_msg_gen.v \
    ../rtl/reaction_ctrl.v \
    ../rtl/reaction_test_top.v

# -------------------------------------------------------------------
# Step 3: Compile testbench
# -------------------------------------------------------------------
vlog +acc -sv -work work \
    tb_reaction_test.v

# -------------------------------------------------------------------
# Step 4: Load and configure simulation
# -------------------------------------------------------------------
vsim -voptargs="+acc" -t 1ps work.tb_reaction_test

# -------------------------------------------------------------------
# Step 5: Add signals to waveform
# -------------------------------------------------------------------
# Clock & Reset
add wave -divider "Clock & Reset"
add wave -color gold   sim:/tb_reaction_test/CLOCK_50
add wave -color red    sim:/tb_reaction_test/KEY0
add wave -color orange sim:/tb_reaction_test/KEY1
add wave -color orange sim:/tb_reaction_test/KEY2

# LEDs
add wave -divider "LEDs"
add wave -color lime   sim:/tb_reaction_test/LEDR0
add wave -color green  sim:/tb_reaction_test/LEDR

# 7-Segment
add wave -divider "7-Segment Displays"
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX7
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX6
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX5
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX4
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX3
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX2
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX1
add wave -color cyan   -radix hexadecimal sim:/tb_reaction_test/HEX0

# LCD
add wave -divider "LCD Interface"
add wave -color yellow sim:/tb_reaction_test/LCD_RS
add wave -color yellow sim:/tb_reaction_test/LCD_EN
add wave -color yellow -radix hexadecimal sim:/tb_reaction_test/LCD_DATA

# Controller state
add wave -divider "Controller State"
add wave -color magenta -radix unsigned sim:/tb_reaction_test/u_dut/u_reaction_ctrl/state
add wave -color white   -radix unsigned sim:/tb_reaction_test/u_dut/u_reaction_ctrl/trial_idx
add wave -color white   -radix unsigned sim:/tb_reaction_test/u_dut/u_reaction_timer/reaction_ms

# Reaction timer internals
add wave -divider "Reaction Timer"
add wave -color cyan    -radix unsigned sim:/tb_reaction_test/u_dut/u_reaction_timer/state
add wave -color yellow  sim:/tb_reaction_test/u_dut/u_reaction_timer/early_press
add wave -color yellow  sim:/tb_reaction_test/u_dut/u_reaction_timer/timed_out
add wave -color lime    sim:/tb_reaction_test/u_dut/u_reaction_timer/measurement_done

# LCD driver state
add wave -divider "LCD Driver"
add wave -color magenta -radix unsigned sim:/tb_reaction_test/u_dut/u_lcd_driver/state
add wave -color cyan    -radix unsigned sim:/tb_reaction_test/u_dut/u_lcd_driver/ns

# -------------------------------------------------------------------
# Step 6: Configure waveform
# -------------------------------------------------------------------
configure wave -signalnamewidth 1
configure wave -timelineunits ns

# -------------------------------------------------------------------
# Step 7: Run simulation
# -------------------------------------------------------------------
echo ""
echo "=============================================================="
echo "  Starting visual reaction speed test simulation..."
echo "  This may take several minutes with realistic timing."
echo "  To accelerate: reduce localparam values in random_wait.v"
echo "    (WAIT_MIN_MS, WAIT_MAX_MS) and reaction_ctrl.v"
echo "    (COUNTDOWN_MS, RESULT_DISPLAY_MS) for sim purposes."
echo "=============================================================="
echo ""

run -all

# -------------------------------------------------------------------
# Step 8: Post-simulation
# -------------------------------------------------------------------
echo ""
echo "=============================================================="
echo "  Simulation finished."
echo "  Wave window shows full signal trace."
echo "=============================================================="
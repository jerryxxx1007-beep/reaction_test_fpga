#=============================================================================
# Script      : sim_all.do
# Project     : Reaction / attention test suite - all four modules
# Simulator   : ModelSim / QuestaSim (tested with ModelSim SE-64 10.6e)
#
# Usage (from this sim/ directory, in a fresh work dir):
#     vsim -do sim_all.do
#
# IMPORTANT - batch-mode time units
#   Every testbench uses `timescale 1ns/1ps`, but ModelSim's `run` argument is
#   interpreted in the TOP-LEVEL precision unit.  Always drive time-controlled
#   runs with an explicit unit ("run 3000ms", not "run 3gm" or bare numbers),
#   and never let a testbench loop without a bound: a runaway $display is what
#   filled a disk during development.
#=============================================================================

if {[file exists work]} { vdel -lib work -all }
vlib work

# ---- shared infrastructure -------------------------------------------------
vlog +acc -work work \
    ../rtl/button_debounce.v \
    ../rtl/seg7_driver.v \
    ../rtl/bin_to_bcd.v

# ---- module 1: visual reaction speed --------------------------------------
vlog +acc -work work \
    ../rtl/random_wait.v \
    ../rtl/reaction_timer.v \
    ../rtl/reaction_ctrl.v \
    ../rtl/lcd_driver.v \
    ../rtl/lcd_msg_gen.v \
    ../rtl/reaction_test_top.v

# ---- module 2: Stroop colour-word interference ----------------------------
vlog +acc -work work \
    ../rtl/vga_timing.v \
    ../rtl/cjk_glyph.v \
    ../rtl/vga_stroop.v \
    ../rtl/stroop_ctrl.v \
    ../rtl/stroop_top.v

# ---- module 3: audio-visual dual task -------------------------------------
vlog +acc -work work \
    ../rtl/buzzer_pwm.v \
    ../rtl/dual_attn_ctrl.v \
    ../rtl/dual_attn_top.v

# ---- module 4: adaptive difficulty ---------------------------------------
vlog +acc -work work \
    ../rtl/adaptive_ctrl.v \
    ../rtl/adaptive_demo_top.v

# ---- testbenches ----------------------------------------------------------
vlog +acc -work work \
    tb_reaction_test.v \
    tb_stroop_test.v \
    tb_dual_attn.v \
    tb_adaptive.v

echo ""
echo "============================================================"
echo "  All modules compiled.  Simulate one of them with:"
echo ""
echo "  Module 1 (Reaction):  vsim -c work.tb_reaction_test -do \"run -all\""
echo "  Module 2 (Stroop):    vsim -c work.tb_stroop_test   -do \"run -all\""
echo "  Module 3 (Dual Attn): vsim -c work.tb_dual_attn     -do \"run -all\""
echo "  Module 4 (Adaptive):  vsim -c work.tb_adaptive      -do \"run -all\""
echo "============================================================"
echo ""
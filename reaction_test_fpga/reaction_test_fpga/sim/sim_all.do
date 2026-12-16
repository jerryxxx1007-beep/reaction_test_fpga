#=============================================================================
# Script      : sim_all.do
# Project     : Reaction Test Suite — All 4 Modules
# Simulator   : ModelSim / QuestaSim
# Usage:      vsim -do sim_all.do
#=============================================================================

# Create library
if {[file exists work]} { vdel -lib work -all }
vlib work

# ---- Compile shared modules ----
vlog +acc -sv -work work \
    ../rtl/button_debounce.v \
    ../rtl/seg7_driver.v \
    ../rtl/lcd_driver.v \
    ../rtl/lcd_msg_gen.v \
    ../rtl/bin_to_bcd.v

# ---- Module 1: Visual Reaction Speed Test ----
vlog +acc -sv -work work \
    ../rtl/random_wait.v \
    ../rtl/reaction_timer.v \
    ../rtl/reaction_ctrl.v \
    ../rtl/reaction_test_top.v

# ---- Module 2: Stroop Colour-Word Test ----
vlog +acc -sv -work work \
    ../rtl/stroop_ctrl.v \
    ../rtl/stroop_top.v

# ---- Module 3: Audio-Visual Dual Attention Test ----
vlog +acc -sv -work work \
    ../rtl/buzzer_pwm.v \
    ../rtl/dual_attn_ctrl.v

# ---- Module 4: Adaptive Difficulty ----
vlog +acc -sv -work work \
    ../rtl/adaptive_ctrl.v

# ---- Testbenches ----
vlog +acc -sv -work work \
    tb_reaction_test.v \
    tb_stroop_test.v \
    tb_dual_attn.v \
    tb_adaptive.v

echo ""
echo "============================================================"
echo "  All modules compiled.  Select a testbench to simulate:"
echo ""
echo "  Module 1 (Reaction):  vsim work.tb_reaction_test"
echo "  Module 2 (Stroop):    vsim work.tb_stroop_test"
echo "  Module 3 (Dual Attn): vsim work.tb_dual_attn"
echo "  Module 4 (Adaptive):  vsim work.tb_adaptive"
echo "============================================================"
echo ""